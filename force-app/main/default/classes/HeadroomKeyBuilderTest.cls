/**
 * Tests that HeadroomKeyBuilder reproduces the org's composite key EXACTLY — same
 * dimension order, UPPER/TRIM, and pipe delimiter — so a key built in Apex resolves
 * the same Budget Line the platform's Budget_Line_Unique_Key__c formula produces.
 */
@isTest
private class HeadroomKeyBuilderTest {

    @isTest
    static void buildsKeyInDeclarativeOrderWithUpperAndTrim() {
        BudgetLineDimensions d = new BudgetLineDimensions();
        d.fiscalYear = ' 2027 ';
        d.country = 'Kenya';
        d.businessUnit = 'core program';
        d.subUnit = 'N/A';
        d.costType = 'N/A';
        d.department = 'N/A';
        d.costCategory = 'Staff Costs';

        // Order MUST be FY | Country | BU | Sub | CostType | Dept | CostCategory.
        System.assertEquals('2027|KENYA|CORE PROGRAM|N/A|N/A|N/A|STAFF COSTS',
            HeadroomKeyBuilder.build(d), 'Key format/order must mirror the org formulas');
    }

    @isTest
    static void nullDimensionsBecomeEmptySegments() {
        BudgetLineDimensions d = new BudgetLineDimensions();
        d.fiscalYear = '2027';
        d.country = 'Kenya';
        // everything else null
        System.assertEquals('2027|KENYA|||||', HeadroomKeyBuilder.build(d),
            'Null dimensions must render as empty segments, matching TEXT(null)');
    }

    @isTest
    static void nullDimensionsObjectIsSafe() {
        System.assertEquals('||||||', HeadroomKeyBuilder.build(null),
            'A null dimensions object must not throw');
    }

    // With the composite-key flow active this compares against the org-generated key; where it
    // is inactive, against the factory's emulation of the same rule. The flow-only parity check
    // is HeadroomAutomationIntegrationTest.compositeKeyFlowMatchesApexKeyBuilder.
    @isTest
    static void matchesRealBudgetLineUniqueKey() {
        Budget_Scenario__c s = HeadroomTestData.makeCurrentScenario();
        Budget_Line__c bl = HeadroomTestData.makeLine(s.Id, 'Kenya', 'Core Program',
            'N/A', 'N/A', 'N/A', 'N/A', -1000000, 300000, 100000, 100000);

        BudgetLineDimensions d = new BudgetLineDimensions();
        d.fiscalYear = bl.Fiscal_Year__c;
        d.country = bl.Country__c;
        d.businessUnit = bl.BusinessUnit__c;
        d.subUnit = bl.Sub__c;
        d.costType = bl.Cost_Type__c;
        d.department = bl.Department__c;
        d.costCategory = bl.Cost_Category__c;

        System.assertEquals(bl.Budget_Line_Unique_Key__c, HeadroomKeyBuilder.build(d),
            'Apex-built key must equal the org-generated Budget_Line_Unique_Key__c');
    }

    /* ---------------- BudgetLineDimensions.suppliedPhrases ---------------- */

    @isTest
    static void suppliedPhrasesListsAllSevenInKeyOrder() {
        BudgetLineDimensions d = new BudgetLineDimensions();
        d.fiscalYear = '2027'; d.country = 'Kenya'; d.businessUnit = 'Core Program';
        d.subUnit = 'Field'; d.department = 'Extension'; d.costType = 'Staff'; d.costCategory = 'Crop Insurance';
        System.assertEquals(new List<String>{
            'fiscal year 2027', 'country Kenya', 'business unit Core Program', 'sub-unit Field',
            'department Extension', 'cost type Staff', 'cost category Crop Insurance'
        }, d.suppliedPhrases(), 'one phrase per supplied dimension, in the fixed dimension order');
    }

    @isTest
    static void suppliedPhrasesOmitsMissingDimensions() {
        BudgetLineDimensions d = new BudgetLineDimensions();
        d.country = 'Rwanda'; d.department = 'Extension';
        System.assertEquals(new List<String>{ 'country Rwanda', 'department Extension' }, d.suppliedPhrases(),
            'only the supplied dimensions, still in dimension order');
    }

    @isTest
    static void suppliedPhrasesEmptyWhenNothingSupplied() {
        System.assertEquals(0, new BudgetLineDimensions().suppliedPhrases().size(), 'no dimensions -> no phrases');
        BudgetLineDimensions blanks = new BudgetLineDimensions();
        blanks.fiscalYear = '  '; blanks.country = ''; blanks.businessUnit = null;
        System.assertEquals(0, blanks.normalize().suppliedPhrases().size(),
            'blank values normalize to missing, so they produce no phrases');
    }

    @isTest
    static void suppliedPhrasesKeepsExplicitNotApplicable() {
        BudgetLineDimensions d = new BudgetLineDimensions();
        d.fiscalYear = ' 2027 '; d.subUnit = 'N/A'; d.costCategory = ' N/A ';
        System.assertEquals(new List<String>{ 'fiscal year 2027', 'sub-unit N/A', 'cost category N/A' },
            d.normalize().suppliedPhrases(), 'N/A is a real value; values are trimmed by normalize()');
    }
}
