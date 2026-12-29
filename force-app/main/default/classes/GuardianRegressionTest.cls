/**
 * GuardianRegressionTest — the Relationship Manager moved from the retired Opportunity.Guardian__c
 * text field to the donor Account's Guardian (Account_Guardian__r.Name). These tests pin that:
 *   - competing grants, funding lineage and Opportunity-start competition show the Account
 *     Guardian as the owner, never the Opportunity Owner;
 *   - several Opportunities on one Account share one Relationship Manager;
 *   - a missing / inaccessible Guardian leaves the owner blank and the FINANCIAL RESULT IDENTICAL;
 *   - an Opportunity without an Account is analyzed normally (no owner, no donor invented);
 *   - a user without access to the funding data is never shown financial figures;
 *   - the Guardian lookup stays bulk-safe (one query per analysis, not per grant).
 *
 * Uses an isolated Systems Change - KE Budget Line (budget only), as CompetingGrantsPhase2Test.
 */
@isTest
private class GuardianRegressionTest {

    private static final String CAT = 'System Change';   // -> Systems Change base
    private static final String BU = 'Systems Change - KE';

    @TestSetup
    static void setup() {
        Budget_Scenario__c s = HeadroomTestData.makeCurrentScenario();
        HeadroomTestData.makeLine(s.Id, 'Kenya', BU, 'N/A', 'N/A', 'N/A', 'N/A', -2000000, 0, 0, 0);
    }

    private static Id lineId() {
        return [SELECT Id FROM Budget_Line__c WHERE BusinessUnit__c = :BU LIMIT 1].Id;
    }

    private static CompetingGrantsResult run() {
        return new CompetingGrantsService().analyze(CAT, 'Kenya', '2027');
    }

    /** A Pipeline grant for an existing donor Account (or no Account), allocated to the test line. */
    private static Opportunity pipelineGrant(Account donor, Account oppAccount, String oppName, Decimal funds) {
        Opportunity opp = new Opportunity(Name = oppName, AccountId = oppAccount == null ? null : oppAccount.Id,
            StageName = 'Negotiation', CloseDate = Date.newInstance(2027, 6, 1));
        insert opp;
        opp.Probability = 25; update opp;   // Pipeline
        GiftCommitment gc = new GiftCommitment(Name = oppName + ' GC', DonorId = donor.Id,
            OpportunityId = opp.Id, Status = 'Active');
        insert gc;
        Restriction__c r = new Restriction__c(Gift_Commitment__c = gc.Id, Restriction_Country__c = 'Kenya',
            Business_Unit__c = BU, Sub_Unit__c = 'N/A', Cost_Type__c = 'N/A', Department_Name__c = 'N/A',
            Cost_Category__c = 'N/A', Line_Item__c = 'N/A', Incremental_Funds__c = 'No',
            Is_this_a_grant_to_a_sub_grantee__c = 'No');
        insert r;
        Fund__c f = new Fund__c(Name = HeadroomTestData.FY); insert f;
        Allocation__c a = new Allocation__c(Restriction__c = r.Id, Fund__c = f.Id, Funds_Allocated__c = funds,
            Budget_Line__c = lineId());
        insert a;
        HeadroomTestData.applyAllocationAutomation(new Set<Id>{ a.Id });   // type from probability
        return opp;
    }

    @isTest
    static void ownerIsAccountGuardianNotOpportunityOwner() {
        HeadroomTestData.makeOppAllocations('Pipeline', new List<Id>{ lineId() }, 300000, 'Kenya', BU, null, 'RM Guardian');
        Test.startTest();
        CompetingGrantsResult c = run();
        Test.stopTest();
        System.assertEquals(1, c.grants.size());
        System.assertEquals('RM Guardian', c.grants[0].owner, 'owner = donor Account Guardian');
        System.assertNotEquals(UserInfo.getName(), c.grants[0].owner, 'never the Opportunity Owner');
        System.assertEquals(1, c.distinctOwnerCount);
    }

    @isTest
    static void multipleOpportunitiesOnSameAccountShareGuardian() {
        Account donor = HeadroomTestData.makeDonorAccount('GRT Shared Donor', 'RM Shared');
        pipelineGrant(donor, donor, 'GRT Shared Grant One', 200000);
        pipelineGrant(donor, donor, 'GRT Shared Grant Two', 300000);
        Test.startTest();
        CompetingGrantsResult c = run();
        Test.stopTest();
        System.assertEquals(2, c.grants.size(), 'two Opportunities, analyzed separately');
        for (CompetingGrant g : c.grants) {
            System.assertEquals('RM Shared', g.owner);
            System.assertEquals(donor.Id, g.accountId);
        }
        System.assertEquals(1, c.distinctOwnerCount, 'one Relationship Manager across both grants');
        System.assertEquals(500000, c.combinedCompeting);
    }

    @isTest
    static void accountWithoutGuardianStillAnalyzed() {
        Account donor = HeadroomTestData.makeDonorAccountWithoutGuardian('GRT No Guardian');
        pipelineGrant(donor, donor, 'GRT No Guardian Grant', 400000);
        Test.startTest();
        CompetingGrantsResult c = run();
        Test.stopTest();
        System.assertEquals(CompetingGrantsResult.Status.FOUND, c.status);
        System.assertEquals(1, c.grants.size());
        System.assertEquals(null, c.grants[0].owner, 'no Guardian -> no owner, nothing fabricated');
        System.assertEquals(0, c.distinctOwnerCount);
        System.assertEquals(400000, c.grants[0].allocatedAmount);
        System.assertEquals(400000, c.combinedCompeting);
        System.assertEquals(2000000, c.securedHeadroom);
    }

    @isTest
    static void opportunityWithoutAccountStillAnalyzed() {
        Account donor = HeadroomTestData.makeDonorAccount('GRT GC Donor', 'RM Donor');
        Opportunity probe = new Opportunity(Name = 'GRT Probe', StageName = 'Negotiation',
            CloseDate = Date.newInstance(2027, 6, 1));
        Database.SaveResult sr = Database.insert(probe, false);
        if (!sr.isSuccess()) {
            // This org requires an Account on every Opportunity, so the case cannot occur in data;
            // the resolver contract for a null Account Id is still pinned.
            System.assertEquals(null, GuardianResolver.nameFor(null));
            return;
        }
        delete probe;
        pipelineGrant(donor, null, 'GRT Accountless Grant', 250000);
        Test.startTest();
        CompetingGrantsResult c = run();
        Test.stopTest();
        System.assertEquals(1, c.grants.size());
        CompetingGrant g = c.grants[0];
        System.assertEquals(null, g.accountId);
        System.assertEquals(null, g.donorName, 'no donor is invented');
        System.assertEquals(null, g.owner, 'Gift Commitment donor is not used as a substitute RM');
        System.assertEquals(250000, g.allocatedAmount);
    }

    @isTest
    static void financialResultUnchangedWhenGuardianInaccessible() {
        // Three grants with three Relationship Managers, created in ONE bulk fixture call (the
        // per-grant chains exceeded the SOQL limit once DLRS fired for each of them).
        HeadroomTestData.makeGrantAllocations(new List<HeadroomTestData.GrantAllocSpec>{
            new HeadroomTestData.GrantAllocSpec('Pipeline', 300000, 'RM A', 1000000),
            new HeadroomTestData.GrantAllocSpec('Likely', 500000, 'RM B', null),
            new HeadroomTestData.GrantAllocSpec('Secured', 400000, HeadroomTestData.DEFAULT_GUARDIAN, null)
        }, lineId(), 'Kenya', BU);

        Test.startTest();
        CompetingGrantsResult visible = run();
        GuardianResolver.resetCache();
        GuardianResolver.forceInaccessible = true;
        CompetingGrantsResult hidden = run();
        Test.stopTest();

        System.assertEquals(3, visible.distinctOwnerCount);
        System.assertEquals(0, hidden.distinctOwnerCount, 'no owners when Guardian is inaccessible');
        // Every financial output is identical.
        System.assertEquals(visible.status, hidden.status);
        System.assertEquals(visible.budgetLineCount, hidden.budgetLineCount);
        System.assertEquals(visible.budgetAmount, hidden.budgetAmount);
        System.assertEquals(visible.securedFunding, hidden.securedFunding);
        System.assertEquals(visible.likelyFunding, hidden.likelyFunding);
        System.assertEquals(visible.pipelineFunding, hidden.pipelineFunding);
        System.assertEquals(visible.securedHeadroom, hidden.securedHeadroom);
        System.assertEquals(visible.forecastHeadroom, hidden.forecastHeadroom);
        System.assertEquals(visible.headroomStatus, hidden.headroomStatus);
        System.assertEquals(visible.combinedCompeting, hidden.combinedCompeting);
        System.assertEquals(visible.probWeightedCompeting, hidden.probWeightedCompeting);
        System.assertEquals(visible.potentialExcess, hidden.potentialExcess);
        System.assertEquals(visible.minimumAdjustmentRequired, hidden.minimumAdjustmentRequired);
        System.assertEquals(visible.severity, hidden.severity);
        System.assertEquals(visible.analysisConfidence, hidden.analysisConfidence);
        System.assertEquals(visible.grants.size(), hidden.grants.size());
        for (Integer i = 0; i < visible.grants.size(); i++) {
            CompetingGrant v = visible.grants[i], h = hidden.grants[i];
            System.assertEquals(v.opportunityId, h.opportunityId);
            System.assertEquals(v.allocatedAmount, h.allocatedAmount);
            System.assertEquals(v.securedExposure, h.securedExposure);
            System.assertEquals(v.likelyExposure, h.likelyExposure);
            System.assertEquals(v.pipelineExposure, h.pipelineExposure);
            System.assertEquals(v.probWeightedAmount, h.probWeightedAmount);
            System.assertNotEquals(null, v.owner);
            System.assertEquals(null, h.owner);
        }
    }

    @isTest
    static void fundingLineageShowsGuardianOnlyWhenAccessible() {
        HeadroomTestData.makeOppAllocations('Pipeline', new List<Id>{ lineId() }, 300000, 'Kenya', BU, null, 'RM Lineage');
        AmaizeGetFundingContext.Request req = new AmaizeGetFundingContext.Request();
        req.country = 'Kenya'; req.businessUnit = BU; req.fiscalYear = 2027;
        req.subUnit = 'N/A'; req.department = 'N/A'; req.costType = 'N/A'; req.costCategory = 'N/A';

        Test.startTest();
        AmaizeGetFundingContext.Result visible = AmaizeGetFundingContext.get(
            new List<AmaizeGetFundingContext.Request>{ req })[0];
        GuardianResolver.resetCache();
        GuardianResolver.forceInaccessible = true;
        AmaizeGetFundingContext.Result hidden = AmaizeGetFundingContext.get(
            new List<AmaizeGetFundingContext.Request>{ req })[0];
        Test.stopTest();

        System.assertEquals(true, visible.found);
        System.assert(visible.summary.contains(' · owner RM Lineage'), visible.summary);
        System.assertEquals(true, hidden.found, 'missing Guardian never blocks the lineage');
        System.assert(!hidden.summary.contains(' · owner '), hidden.summary);
        System.assertEquals(visible.summary.replace(' · owner RM Lineage', ''), hidden.summary,
            'only the optional owner text differs; every figure is unchanged');
    }

    @isTest
    static void opportunityDirectionResolvesFocusGuardian() {
        HeadroomTestData.makeOppAllocations('Pipeline', new List<Id>{ lineId() }, 300000, 'Kenya', BU, null, 'RM Focus');
        String name = [SELECT Name FROM Opportunity WHERE Account.Name LIKE 'HR Multi Donor%' LIMIT 1].Name;
        Test.startTest();
        FundingContext fc = new FundingContextService().forOpportunity(name);
        OpportunityCompetition oc = new CompetingGrantsService().analyzeForOpportunity(name);
        Test.stopTest();
        System.assertEquals(FundingContext.Status.FOUND_OPPORTUNITY, fc.status);
        System.assertEquals('RM Focus', fc.guardianByAccountId.get(fc.focusOpportunity.AccountId));
        System.assertEquals(OpportunityCompetition.Status.FOUND, oc.status);
        System.assertEquals('RM Focus', oc.owner);
    }

    @isTest
    static void guardianLookupIsBulkSafe() {
        // Many grants on distinct donors: the Guardian lookup must stay ONE query per analysis.
        List<HeadroomTestData.AllocSpec> specs = new List<HeadroomTestData.AllocSpec>();
        for (Integer i = 0; i < 12; i++) { specs.add(new HeadroomTestData.AllocSpec('Pipeline', 10000)); }
        HeadroomTestData.makeAllocations(specs, lineId(), 'Kenya', BU);

        Test.startTest();
        GuardianResolver.forceInaccessible = true;     // baseline: no Guardian query at all
        Integer before = Limits.getQueries();
        CompetingGrantsResult withoutLookup = run();
        Integer baseline = Limits.getQueries() - before;
        GuardianResolver.forceInaccessible = false;
        GuardianResolver.resetCache();
        before = Limits.getQueries();
        CompetingGrantsResult withLookup = run();
        Integer used = Limits.getQueries() - before;
        Test.stopTest();

        System.assertEquals(12, withLookup.grants.size());
        System.assertEquals(baseline + 1, used, 'exactly one extra query for all 12 grants');
        for (CompetingGrant g : withLookup.grants) {
            System.assertEquals(HeadroomTestData.DEFAULT_GUARDIAN, g.owner);
        }
        System.assertEquals(withoutLookup.combinedCompeting, withLookup.combinedCompeting);
    }

    @isTest
    static void unauthorizedUserIsNotShownFinancials() {
        HeadroomTestData.makeOppAllocations('Pipeline', new List<Id>{ lineId() }, 300000, 'Kenya', BU, null, 'RM Secret');
        User u = GuardianTestUsers.minimumAccessUser();
        CompetingGrantsResult c;
        Exception denied;
        Test.startTest();
        System.runAs(u) {
            try {
                c = run();
            } catch (Exception e) {
                denied = e;
            }
        }
        Test.stopTest();
        if (denied != null) {
            System.assert(denied instanceof QueryException || denied instanceof NoAccessException,
                'user-mode access failure, not a system-mode fallback: ' + denied);
            return;
        }
        System.assertNotEquals(CompetingGrantsResult.Status.FOUND, c.status, 'no governed result for this user');
        System.assertEquals(0, c.budgetLineCount);
        System.assertEquals(0, c.securedHeadroom);
        System.assert(c.grants == null || c.grants.isEmpty(), 'no grants, owners or amounts exposed');
    }
}
