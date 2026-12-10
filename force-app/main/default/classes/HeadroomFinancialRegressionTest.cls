/**
 * HeadroomFinancialRegressionTest — pins two financial rules that other tests only exercise
 * indirectly:
 *   - probability-weighted exposure equals Funds Allocated x the grant's probability, summed
 *     over the competing (Likely + Pipeline) allocations;
 *   - only the CURRENT Budget Scenario is aggregated: a line in a non-current scenario for the
 *     same program, country and year is never counted.
 * Uses an isolated Systems Change - KE Budget Line (budget only), as CompetingGrantsPhase2Test.
 */
@isTest
private class HeadroomFinancialRegressionTest {

    private static final String CAT = 'System Change';   // -> Systems Change base
    private static final String BU = 'Systems Change - KE';

    @TestSetup
    static void setup() {
        Budget_Scenario__c s = HeadroomTestData.makeCurrentScenario();
        HeadroomTestData.makeLine(s.Id, 'Kenya', BU, 'N/A', 'N/A', 'N/A', 'N/A', -2000000, 0, 0, 0);
    }

    private static Id lineId() {
        return [SELECT Id FROM Budget_Line__c WHERE BusinessUnit__c = :BU
                AND Budget_Scenario__r.Is_Current_Scenario__c = true LIMIT 1].Id;
    }

    private static CompetingGrantsResult run() {
        return new CompetingGrantsService().analyze(CAT, 'Kenya', HeadroomTestData.FY);
    }

    @isTest
    static void probabilityWeightedExposureIsFundsTimesProbability() {
        // Pipeline grant at 25% for 400K, Likely grant at 75% for 200K.
        List<Allocation__c> allocs = HeadroomTestData.makeAllocations(new List<HeadroomTestData.AllocSpec>{
            new HeadroomTestData.AllocSpec('Pipeline', 400000),
            new HeadroomTestData.AllocSpec('Likely', 200000)
        }, lineId(), 'Kenya', BU);
        // Identify each grant by its Opportunity Id (not by an amount, whose Decimal scale varies).
        Map<Id, Id> oppByAllocation = new Map<Id, Id>();
        for (Allocation__c a : [SELECT Id, Restriction__r.Gift_Commitment__r.OpportunityId
                                FROM Allocation__c WHERE Id IN :new Map<Id, Allocation__c>(allocs).keySet()]) {
            oppByAllocation.put(a.Id, a.Restriction__r.Gift_Commitment__r.OpportunityId);
        }
        Id pipelineOpp = oppByAllocation.get(allocs[0].Id);
        Id likelyOpp = oppByAllocation.get(allocs[1].Id);

        Test.startTest();
        CompetingGrantsResult c = run();
        Test.stopTest();

        System.assertEquals(600000, c.combinedCompeting, '400K + 200K competing');
        System.assertEquals(400000, c.combinedPipelineExposure);
        System.assertEquals(200000, c.combinedLikelyExposure);
        System.assertEquals(250000, c.probWeightedCompeting, '400K x 25% + 200K x 75%');
        Map<Id, CompetingGrant> grantByOpp = new Map<Id, CompetingGrant>();
        for (CompetingGrant g : c.grants) { grantByOpp.put(g.opportunityId, g); }
        System.assertEquals(2, grantByOpp.size(), 'two competing grants');
        CompetingGrant pipeline = grantByOpp.get(pipelineOpp), likely = grantByOpp.get(likelyOpp);
        System.assertNotEquals(null, pipeline, 'the Pipeline grant is analyzed');
        System.assertNotEquals(null, likely, 'the Likely grant is analyzed');
        System.assertEquals(400000, pipeline.pipelineExposure, 'Pipeline exposure 400K');
        System.assertEquals(0, pipeline.likelyExposure);
        System.assertEquals(200000, likely.likelyExposure, 'Likely exposure 200K');
        System.assertEquals(0, likely.pipelineExposure);
        System.assertEquals(100000, pipeline.probWeightedAmount, 'Pipeline 400K x 25%');
        System.assertEquals(150000, likely.probWeightedAmount, 'Likely 200K x 75%');
    }

    @isTest
    static void nonCurrentScenarioLinesAreExcluded() {
        Budget_Scenario__c old = new Budget_Scenario__c(
            Scenario_Type__c = 'Forecast Scenario',
            Effective_Date__c = Date.newInstance(2026, 1, 1),
            External_Key__c = 'HEADROOM-TEST-SCENARIO-2027-SUPERSEDED',
            Is_Current_Scenario__c = false,
            Fiscal_Year__c = HeadroomTestData.FY);
        insert old;
        // Same program, country and year; a different Department keeps the composite key unique.
        HeadroomTestData.makeLine(old.Id, 'Kenya', BU, 'N/A', 'Extension', 'N/A', 'N/A', -9000000, 1000000, 0, 0);

        Test.startTest();
        CompetingGrantsResult c = run();
        List<Budget_Line__c> portfolio = new BudgetLineSelector().findPortfolio('Kenya', HeadroomTestData.FY);
        Test.stopTest();

        System.assertEquals(CompetingGrantsResult.Status.FOUND, c.status);
        System.assertEquals(1, c.budgetLineCount, 'only the current-scenario line qualifies');
        System.assertEquals(2000000, c.budgetAmount, 'the superseded 9.0M budget is not added');
        System.assertEquals(0, c.securedFunding, 'the superseded 1.0M secured funding is not added');
        System.assertEquals(2000000, c.securedHeadroom);
        for (Budget_Line__c bl : portfolio) {
            System.assertNotEquals(-9000000, bl.Budget_Amount__c, 'portfolio view excludes the non-current scenario');
        }
    }
}
