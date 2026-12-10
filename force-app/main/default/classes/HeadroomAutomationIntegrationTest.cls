/**
 * HeadroomAutomationIntegrationTest — verifies the org automation the Headroom data model relies
 * on, with HeadroomTestData's emulation switched OFF, so only the real flows and rollups act:
 *   - "Budget Line Unique Composite Key" (before-save) builds Budget_Line_Unique_Key__c exactly
 *     as HeadroomKeyBuilder does;
 *   - "Automatically Classify Allocation Type by Opportunity Probability" sets the type
 *     (and Approved status for Secured) from the grant's probability;
 *   - "Allocation - Budget Line Linking" links an allocation to the line matching its key;
 *   - the DLRS rollup turns an Approved Secured allocation into Budget Line Secured Funding.
 *
 * These tests REQUIRE the three record-triggered flows to be active. Run them in orgs where the
 * automation is live; leave them out of a test run where those flows are still inactive (the
 * unit tests stay valid there through the factory emulation).
 */
@isTest
private class HeadroomAutomationIntegrationTest {

    private static final String BU = 'Core Program - KE';

    @TestSetup
    static void setup() {
        HeadroomTestData.makeCurrentScenario();
    }

    private static Id scenarioId() {
        return [SELECT Id FROM Budget_Scenario__c WHERE Is_Current_Scenario__c = true LIMIT 1].Id;
    }

    private static Allocation__c requery(Id allocationId) {
        return [SELECT Id, Allocation_Type__c, Allocation_Status__c, Budget_Line__c, Allocation_Date__c
                FROM Allocation__c WHERE Id = :allocationId];
    }

    @isTest
    static void compositeKeyFlowMatchesApexKeyBuilder() {
        HeadroomTestData.emulateAutomation = false;
        Budget_Line__c bl = HeadroomTestData.makeLine(scenarioId(), 'Kenya', 'Core Program',
            'N/A', 'N/A', 'N/A', 'N/A', -1000000, 300000, 100000, 100000);

        BudgetLineDimensions d = new BudgetLineDimensions();
        d.fiscalYear = bl.Fiscal_Year__c;
        d.country = bl.Country__c;
        d.businessUnit = bl.BusinessUnit__c;
        d.subUnit = bl.Sub__c;
        d.costType = bl.Cost_Type__c;
        d.department = bl.Department__c;
        d.costCategory = bl.Cost_Category__c;

        System.assertNotEquals(null, bl.Budget_Line_Unique_Key__c, 'the composite-key flow must populate the key');
        System.assertEquals(bl.Budget_Line_Unique_Key__c, HeadroomKeyBuilder.build(d),
            'Apex-built key must equal the org-generated Budget_Line_Unique_Key__c');
    }

    @isTest
    static void classificationFlowSetsTypeAndStatusFromProbability() {
        HeadroomTestData.emulateAutomation = false;
        // No Budget Line matches these dimensions, so linking does not interfere.
        Allocation__c secured = HeadroomTestData.makeAllocation('Secured', 100000, null,
            'Kenya', BU, 'N/A', 'N/A', 'N/A', 'N/A');
        Allocation__c likely = HeadroomTestData.makeAllocation('Likely', 100000, null,
            'Kenya', BU, 'N/A', 'N/A', 'N/A', 'N/A');
        Allocation__c pipeline = HeadroomTestData.makeAllocation('Pipeline', 100000, null,
            'Kenya', BU, 'N/A', 'N/A', 'N/A', 'N/A');

        Allocation__c s = requery(secured.Id), l = requery(likely.Id), p = requery(pipeline.Id);
        System.assertEquals('Secured', s.Allocation_Type__c, '100% -> Secured');
        System.assertEquals('Approved', s.Allocation_Status__c, 'Secured is auto-approved');
        System.assertEquals('Likely', l.Allocation_Type__c, '75% -> Likely');
        System.assertEquals('Pipeline', p.Allocation_Type__c, '25% -> Pipeline');
    }

    @isTest
    static void linkingFlowLinksAllocationByMatchKey() {
        HeadroomTestData.emulateAutomation = false;
        Budget_Line__c line = HeadroomTestData.makeLine(scenarioId(), 'Kenya', BU,
            'N/A', 'N/A', 'N/A', 'N/A', -800000, 0, 0, 0);
        Allocation__c a = HeadroomTestData.makeAllocation('Pipeline', 200000, null,
            'Kenya', BU, 'N/A', 'N/A', 'N/A', 'N/A');

        Allocation__c linked = requery(a.Id);
        System.assertEquals(line.Id, linked.Budget_Line__c, 'linked to the line whose key equals the match key');
        System.assertEquals(Date.today(), linked.Allocation_Date__c, 'linking stamps the allocation date');
        System.assertEquals(true, [SELECT Matched__c FROM Budget_Line__c WHERE Id = :line.Id].Matched__c,
            'the linked Budget Line is marked Matched');
    }

    @isTest
    static void securedAllocationRollsUpToBudgetLine() {
        HeadroomTestData.emulateAutomation = false;
        Budget_Line__c line = HeadroomTestData.makeLine(scenarioId(), 'Rwanda', 'Core Program - RW',
            'N/A', 'N/A', 'N/A', 'N/A', -2000000, 0, 0, 0);
        // Kenya restriction dimensions match no Rwanda line key, so the direct link stands.
        HeadroomTestData.makeAllocation('Secured', 750000, line.Id,
            'Kenya', BU, 'N/A', 'N/A', 'N/A', 'N/A');

        Budget_Line__c after = HeadroomTestData.requery(line.Id);
        System.assertEquals(750000, after.Secured_Funding__c,
            'classification (Approved Secured) + DLRS rollup fund the line');
        System.assertEquals(1250000, after.Secured_Headroom__c, '2.0M budget - 750K secured');
    }
}
