/**
 * AmaizeTestData — shared test data factory for the A-maize-ing test classes.
 *
 * Creates the same fictional grants and headroom rows the demo uses, so every
 * test runs against realistic, predictable data without relying on org data
 * (no SeeAllData). Each test class calls makeAll() from its @TestSetup.
 */
@isTest
public class AmaizeTestData {

    /** Insert a representative set of Accounts, Opportunities, and Headroom rows. */
    public static void makeAll() {
        // Grants, donors, Guardians, Gift Commitments and Restrictions (shared with tests that
        // must also run in orgs without the legacy Headroom_Record__c object).
        GrantContextTestData.makeGrants();

        // Headroom rows: one GREEN (Kenya Core), one RED (Rwanda Tree), one AMBER (Kenya Carbon).
        insert new List<Headroom_Record__c>{
            new Headroom_Record__c(Name = 'AMAIZE: Kenya - Core Program - 2027',
                Country__c = 'Kenya', Program__c = 'Core Program', Year__c = 2027,
                Budgeted_Cost__c = 4200000, Secured_Restricted__c = 3100000,
                Prob_Weighted_Restricted__c = 3550000, Likely30_Restricted__c = 3850000,
                Likely50_Restricted__c = 3700000),
            new Headroom_Record__c(Name = 'AMAIZE: Rwanda - Agroforestry/Tree - 2027',
                Country__c = 'Rwanda', Program__c = 'Agroforestry/Tree', Year__c = 2027,
                Budgeted_Cost__c = 900000, Secured_Restricted__c = 1050000,
                Prob_Weighted_Restricted__c = 1050000, Likely30_Restricted__c = 1050000,
                Likely50_Restricted__c = 1050000),
            new Headroom_Record__c(Name = 'AMAIZE: Kenya - Carbon - 2027',
                Country__c = 'Kenya', Program__c = 'Carbon', Year__c = 2027,
                Budgeted_Cost__c = 1800000, Secured_Restricted__c = 500000,
                Prob_Weighted_Restricted__c = 2000000, Likely30_Restricted__c = 2000000,
                Likely50_Restricted__c = 2000000)
        };

        // ---------------------------------------------------------------------------------
        // Budget_Scenario__c / Budget_Line__c fixtures — the REAL headroom data model that
        // AmaizeCheckHeadroom / AmaizeFindPrograms now read from. BusinessUnit__c is a
        // RESTRICTED picklist of One Acre Fund's actual business units (no "Carbon" or
        // "Agroforestry" values exist), so these fixtures use real values and are kept
        // separate from the Headroom_Record__c/Opportunity theme names above by design —
        // none of the three BusinessUnit__c values below overlap with an existing grant's
        // Theme_Tag__c, so AmaizeSearchSimilarGrantsTest's exact match counts are unaffected.
        //
        // One current scenario, with lines covering all three Headroom_status__c tri-states:
        //   Kenya  / Core Program      -> Headroom Available      ($1.1M >= $250K)
        //   Rwanda / Farm Input Sales  -> Headroom Unavailable     (-$150K, negative)
        //   Kenya  / Field Building    -> Some Headroom Available  ($100K, positive but < $250K)
        // ---------------------------------------------------------------------------------
        Budget_Scenario__c scenario = new Budget_Scenario__c(
            Scenario_Type__c = 'Forecast Scenario',
            Effective_Date__c = Date.newInstance(2027, 1, 1),
            External_Key__c = 'AMAIZE-DEMO-SCENARIO-2027',
            Is_Current_Scenario__c = true,
            Fiscal_Year__c = '2027');
        insert scenario;

        // Budget_Line__c.Name is an auto-number field (not writeable) — identity for these
        // demo rows is carried by Country__c/BusinessUnit__c/Fiscal_Year__c instead.
        insert new List<Budget_Line__c>{
            new Budget_Line__c(
                Budget_Scenario__c = scenario.Id, Country__c = 'Kenya', BusinessUnit__c = 'Core Program',
                Fiscal_Year__c = '2027', Budget_Amount__c = -4200000, Secured_Funding__c = 3100000),
            new Budget_Line__c(
                Budget_Scenario__c = scenario.Id, Country__c = 'Rwanda', BusinessUnit__c = 'Farm Input Sales',
                Fiscal_Year__c = '2027', Budget_Amount__c = -900000, Secured_Funding__c = 1050000),
            new Budget_Line__c(
                Budget_Scenario__c = scenario.Id, Country__c = 'Kenya', BusinessUnit__c = 'Field Building',
                Fiscal_Year__c = '2027', Budget_Amount__c = -1800000, Secured_Funding__c = 1700000)
        };
    }

    /** Return the Id of the current Budget_Scenario__c created by makeAll(), for tests
     *  that need to insert extra Budget_Line__c rows under the same current scenario. */
    public static Id currentScenarioId() {
        return [SELECT Id FROM Budget_Scenario__c WHERE Is_Current_Scenario__c = true LIMIT 1].Id;
    }

    /** Return the Id of a seeded grant by (partial) name, for tests that need it. */
    public static Id oppId(String namePart) {
        return GrantContextTestData.oppId(namePart);
    }
}