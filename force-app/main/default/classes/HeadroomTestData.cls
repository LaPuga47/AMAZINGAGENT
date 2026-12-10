/**
 * HeadroomTestData — test data factory for the Budget-Line-first headroom analysis.
 *
 * Kept separate from AmaizeTestData so the existing demo tests are untouched. Builds a
 * single current Budget_Scenario__c and precise Budget_Line__c rows (with the seven
 * identifying dimensions), and — for the allocation cases — the full
 * Account -> GiftCommitment -> Restriction (+ Fund) -> Allocation chain the org uses.
 *
 * No SeeAllData.
 *
 * ORG AUTOMATION. Three record-triggered flows normally maintain fields these fixtures rely on:
 *   - "Budget Line Unique Composite Key"  sets Budget_Line__c.Budget_Line_Unique_Key__c;
 *   - "Automatically Classify Allocation Type by Opportunity Probability" sets
 *     Allocation_Type__c (and Allocation_Status__c = Approved for Secured);
 *   - "Allocation - Budget Line Linking"  links an Allocation to the Budget Line whose key
 *     equals its Allocation_Match_Key__c (Budget_Line__c, Allocation_Date__c, line Matched__c).
 * Those flows are not active in every org. After each insert the factory checks whether the
 * automation ran and, only where it did not, applies the SAME rules itself
 * (applyLineAutomation / applyAllocationAutomation). With the flows active this is a no-op,
 * so fixtures end in the same state either way. HeadroomAutomationIntegrationTest switches the
 * emulation off (emulateAutomation = false) to verify the real flows.
 *
 * The Relationship Manager is the donor Account's Guardian (Account_Guardian__c, a Contact).
 * Opportunities carry no Country/Theme tag or Guardian text field — those Opportunity fields
 * do not exist in every target org; country and program come from the Restriction.
 */
@isTest
public class HeadroomTestData {

    public static final String FY = '2027';

    /**
     * When true (default), fill in flow-maintained fields only where the org's automation did
     * not run. HeadroomAutomationIntegrationTest sets this false to test the real flows.
     */
    public static Boolean emulateAutomation = true;

    /** Insert the one current budget scenario for FY2027. */
    public static Budget_Scenario__c makeCurrentScenario() {
        Budget_Scenario__c s = new Budget_Scenario__c(
            Scenario_Type__c = 'Forecast Scenario',
            Effective_Date__c = Date.newInstance(2027, 1, 1),
            External_Key__c = 'HEADROOM-TEST-SCENARIO-2027',
            Is_Current_Scenario__c = true,
            Fiscal_Year__c = FY);
        insert s;
        return s;
    }

    /** Insert a Budget Line with all seven dimensions and funding figures; return it requeried. */
    public static Budget_Line__c makeLine(Id scenarioId, String country, String businessUnit,
            String subUnit, String department, String costType, String costCategory,
            Decimal budgetAmount, Decimal secured, Decimal likely, Decimal pipeline) {
        Budget_Line__c bl = new Budget_Line__c(
            Budget_Scenario__c = scenarioId,
            Country__c = country,
            BusinessUnit__c = businessUnit,
            Sub__c = subUnit,
            Department__c = department,
            Cost_Type__c = costType,
            Cost_Category__c = costCategory,
            Fiscal_Year__c = FY,
            Budget_Amount__c = budgetAmount,
            Secured_Funding__c = secured,
            Likely_Funding__c = likely,
            Pipeline_Funding__c = pipeline);
        insert bl;
        applyLineAutomation(new Set<Id>{ bl.Id });
        return requery(bl.Id);
    }

    /** As makeLine, but for an explicit fiscal year (for multi-year / next-available-year tests). */
    public static Budget_Line__c makeLineForYear(Id scenarioId, String year, String country, String businessUnit,
            String subUnit, String department, String costType, String costCategory,
            Decimal budgetAmount, Decimal secured, Decimal likely, Decimal pipeline) {
        Budget_Line__c bl = new Budget_Line__c(
            Budget_Scenario__c = scenarioId,
            Country__c = country,
            BusinessUnit__c = businessUnit,
            Sub__c = subUnit,
            Department__c = department,
            Cost_Type__c = costType,
            Cost_Category__c = costCategory,
            Fiscal_Year__c = year,
            Budget_Amount__c = budgetAmount,
            Secured_Funding__c = secured,
            Likely_Funding__c = likely,
            Pipeline_Funding__c = pipeline);
        insert bl;
        applyLineAutomation(new Set<Id>{ bl.Id });
        return requery(bl.Id);
    }

    /** Requery a Budget Line with every field the headroom code reads (incl. formula fields). */
    public static Budget_Line__c requery(Id budgetLineId) {
        return [
            SELECT Id, Name, Fiscal_Year__c, Country__c, BusinessUnit__c, Sub__c, Department__c,
                   Cost_Type__c, Cost_Category__c, Budget_Line_Unique_Key__c, CurrencyIsoCode,
                   Budget_Amount__c, Secured_Funding__c, Likely_Funding__c, Pipeline_Funding__c,
                   Forecast_Funding__c, Secured_Headroom__c, Forecast_Headroom__c,
                   Headroom_status__c, Matched__c
            FROM Budget_Line__c WHERE Id = :budgetLineId
        ];
    }

    /**
     * Create one Allocation through the full required chain. When budgetLineId is given
     * it is set as the DIRECT link; when null the allocation is left for the Match Key
     * path. The restriction dimensions drive Allocation_Match_Key__c.
     *
     * The org's "Classify Allocation Type by Probability" flow OWNS Allocation_Type__c
     * (Secured=100%, Likely=50-99%, Pipeline<50%), so we don't set it directly — we set
     * the linked grant's Probability to the value that yields desiredType, and let the
     * flow classify. This exercises the real classification rather than fighting it.
     */
    public static Allocation__c makeAllocation(String desiredType, Decimal funds, Id budgetLineId,
            String country, String businessUnit, String subUnit,
            String costType, String department, String costCategory) {
        Account donor = makeDonorAccount('Headroom Test Donor');

        // Grant with a controlled probability. Amount is left unset so the org's
        // "Opportunity After Save Flow" does not attempt to send a templated email.
        Opportunity opp = new Opportunity(
            Name = 'HR TEST OPP', AccountId = donor.Id,
            StageName = 'Negotiation', CloseDate = Date.newInstance(2027, 6, 1));
        insert opp;
        opp.Probability = probabilityFor(desiredType);
        update opp;

        GiftCommitment gc = new GiftCommitment(
            Name = 'HR TEST GC', DonorId = donor.Id, OpportunityId = opp.Id, Status = 'Active');
        insert gc;

        Restriction__c restr = new Restriction__c(
            Gift_Commitment__c = gc.Id,
            Restriction_Country__c = country,
            Business_Unit__c = businessUnit,
            Sub_Unit__c = subUnit,
            Cost_Type__c = costType,
            Department_Name__c = department,
            Cost_Category__c = costCategory,
            Line_Item__c = 'N/A',
            Incremental_Funds__c = 'No',
            Is_this_a_grant_to_a_sub_grantee__c = 'No');
        insert restr;

        Fund__c fund = new Fund__c(Name = FY);
        insert fund;

        Allocation__c a = new Allocation__c(
            Restriction__c = restr.Id,
            Fund__c = fund.Id,
            Funds_Allocated__c = funds);
        if (budgetLineId != null) {
            a.Budget_Line__c = budgetLineId;
        }
        insert a;
        applyAllocationAutomation(new Set<Id>{ a.Id });
        return a;
    }

    /* ---------------- org automation (applied only where it did not run) ---------------- */

    /**
     * "Budget Line Unique Composite Key" rule: Budget_Line_Unique_Key__c =
     * UPPER(TRIM(TEXT(FY))) | Country | Business Unit | Sub-Unit | Cost Type | Department | Cost Category.
     * Applied only to lines whose key is still blank (i.e. the before-save flow did not run).
     */
    public static void applyLineAutomation(Set<Id> lineIds) {
        if (!emulateAutomation || lineIds == null || lineIds.isEmpty()) { return; }
        List<Budget_Line__c> toUpdate = new List<Budget_Line__c>();
        for (Budget_Line__c bl : [
                SELECT Id, Fiscal_Year__c, Country__c, BusinessUnit__c, Sub__c, Cost_Type__c,
                       Department__c, Cost_Category__c, Budget_Line_Unique_Key__c
                FROM Budget_Line__c WHERE Id IN :lineIds]) {
            if (bl.Budget_Line_Unique_Key__c == null) {
                bl.Budget_Line_Unique_Key__c = String.join(new List<String>{
                    keySegment(bl.Fiscal_Year__c), keySegment(bl.Country__c), keySegment(bl.BusinessUnit__c),
                    keySegment(bl.Sub__c), keySegment(bl.Cost_Type__c), keySegment(bl.Department__c),
                    keySegment(bl.Cost_Category__c) }, '|');
                toUpdate.add(bl);
            }
        }
        if (!toUpdate.isEmpty()) { update toUpdate; }
    }

    private static String keySegment(String value) {
        return value == null ? '' : value.trim().toUpperCase();
    }

    /**
     * The two Allocation after-save flows' rules, applied only where they did not run:
     *   - Classification (when Probability__c is set and Allocation_Type__c is still blank):
     *     100% -> Secured + Allocation_Status__c Approved; 50-99% -> Likely; otherwise Pipeline.
     *   - Linking (when a Budget Line's unique key equals Allocation_Match_Key__c and the
     *     allocation is not already linked to it): Budget_Line__c = that line,
     *     Allocation_Date__c = today, and the line's Matched__c = true.
     * Saving the result fires the same DLRS rollups the flows' own updates would.
     */
    public static void applyAllocationAutomation(Set<Id> allocationIds) {
        if (!emulateAutomation || allocationIds == null || allocationIds.isEmpty()) { return; }
        List<Allocation__c> allocs = [
            SELECT Id, Probability__c, Allocation_Type__c, Allocation_Status__c,
                   Allocation_Match_Key__c, Budget_Line__c, Allocation_Date__c
            FROM Allocation__c WHERE Id IN :allocationIds];

        Set<String> keys = new Set<String>();
        for (Allocation__c a : allocs) {
            if (String.isNotBlank(a.Allocation_Match_Key__c)) { keys.add(a.Allocation_Match_Key__c); }
        }
        Map<String, Id> lineByKey = new Map<String, Id>();
        if (!keys.isEmpty()) {
            for (Budget_Line__c bl : [
                    SELECT Id, Budget_Line_Unique_Key__c FROM Budget_Line__c
                    WHERE Budget_Line_Unique_Key__c IN :keys ORDER BY CreatedDate, Id]) {
                String k = bl.Budget_Line_Unique_Key__c.toUpperCase();
                if (!lineByKey.containsKey(k)) { lineByKey.put(k, bl.Id); }
            }
        }

        List<Allocation__c> toUpdate = new List<Allocation__c>();
        Set<Id> matchedLineIds = new Set<Id>();
        for (Allocation__c a : allocs) {
            Boolean changed = false;
            if (a.Allocation_Type__c == null && a.Probability__c != null) {
                if (a.Probability__c == 100) {
                    a.Allocation_Type__c = 'Secured';
                    a.Allocation_Status__c = 'Approved';
                } else if (a.Probability__c >= 50 && a.Probability__c <= 99) {
                    a.Allocation_Type__c = 'Likely';
                } else {
                    a.Allocation_Type__c = 'Pipeline';
                }
                changed = true;
            }
            Id lineId = String.isBlank(a.Allocation_Match_Key__c)
                ? null : lineByKey.get(a.Allocation_Match_Key__c.toUpperCase());
            if (lineId != null && (a.Budget_Line__c != lineId || a.Allocation_Date__c == null)) {
                a.Budget_Line__c = lineId;
                a.Allocation_Date__c = Date.today();
                matchedLineIds.add(lineId);
                changed = true;
            }
            if (changed) {
                toUpdate.add(new Allocation__c(Id = a.Id, Allocation_Type__c = a.Allocation_Type__c,
                    Allocation_Status__c = a.Allocation_Status__c, Budget_Line__c = a.Budget_Line__c,
                    Allocation_Date__c = a.Allocation_Date__c));
            }
        }
        if (!toUpdate.isEmpty()) { update toUpdate; }
        if (!matchedLineIds.isEmpty()) {
            List<Budget_Line__c> lines = new List<Budget_Line__c>();
            for (Id lid : matchedLineIds) { lines.add(new Budget_Line__c(Id = lid, Matched__c = true)); }
            update lines;
        }
    }

    /** Grant probability that makes the classifier flow produce the wanted Allocation Type. */
    private static Integer probabilityFor(String desiredType) {
        if (desiredType == 'Secured') { return 100; }
        if (desiredType == 'Likely') { return 75; }
        return 25; // Pipeline
    }

    /** One allocation to seed, all directly linked to a single Budget Line. */
    public class AllocSpec {
        public String desiredType;
        public Decimal funds;
        public AllocSpec(String desiredType, Decimal funds) {
            this.desiredType = desiredType;
            this.funds = funds;
        }
    }

    /**
     * Bulk-create several allocations DIRECTLY linked to one Budget Line, batching each
     * object's DML into a single statement so the DLRS trigger and org flows run in bulk
     * (avoids the per-record SOQL blowout of creating chains one at a time). Restriction
     * dimensions are all-N/A under the given country/business unit.
     */
    public static List<Allocation__c> makeAllocations(List<AllocSpec> specs, Id budgetLineId,
            String country, String businessUnit) {
        // Every bulk donor shares the default Guardian, so all grants have one Relationship Manager.
        Contact guardian = guardianContact(DEFAULT_GUARDIAN);
        Id rt = businessAccountRecordTypeId();
        List<Account> accounts = new List<Account>();
        for (Integer i = 0; i < specs.size(); i++) {
            donorCounter++;
            Account a = new Account(
                Name = 'HR Bulk Donor ' + donorCounter, Type = 'Foundation',
                Account_Guardian__c = guardian.Id, BillingCity = 'Nairobi', BillingCountry = 'Kenya');
            if (rt != null) { a.RecordTypeId = rt; }
            accounts.add(a);
        }
        Database.DMLOptions dml = new Database.DMLOptions();
        dml.duplicateRuleHeader.allowSave = true;
        Database.insert(accounts, dml);

        List<Opportunity> opps = new List<Opportunity>();
        for (Integer i = 0; i < specs.size(); i++) {
            opps.add(new Opportunity(
                Name = 'HR Bulk OPP ' + i, AccountId = accounts[i].Id,
                StageName = 'Negotiation', CloseDate = Date.newInstance(2027, 6, 1)));
        }
        insert opps;
        for (Integer i = 0; i < specs.size(); i++) {
            opps[i].Probability = probabilityFor(specs[i].desiredType);
        }
        update opps;

        List<GiftCommitment> gcs = new List<GiftCommitment>();
        for (Integer i = 0; i < specs.size(); i++) {
            gcs.add(new GiftCommitment(
                Name = 'HR Bulk GC ' + i, DonorId = accounts[i].Id,
                OpportunityId = opps[i].Id, Status = 'Active'));
        }
        insert gcs;

        List<Restriction__c> restrs = new List<Restriction__c>();
        for (Integer i = 0; i < specs.size(); i++) {
            restrs.add(new Restriction__c(
                Gift_Commitment__c = gcs[i].Id,
                Restriction_Country__c = country,
                Business_Unit__c = businessUnit,
                Sub_Unit__c = 'N/A', Cost_Type__c = 'N/A', Department_Name__c = 'N/A',
                Cost_Category__c = 'N/A', Line_Item__c = 'N/A',
                Incremental_Funds__c = 'No', Is_this_a_grant_to_a_sub_grantee__c = 'No'));
        }
        insert restrs;

        List<Fund__c> funds = new List<Fund__c>();
        for (Integer i = 0; i < specs.size(); i++) {
            funds.add(new Fund__c(Name = FY));
        }
        insert funds;

        List<Allocation__c> allocs = new List<Allocation__c>();
        for (Integer i = 0; i < specs.size(); i++) {
            allocs.add(new Allocation__c(
                Restriction__c = restrs[i].Id, Fund__c = funds[i].Id,
                Funds_Allocated__c = specs[i].funds, Budget_Line__c = budgetLineId));
        }
        insert allocs;
        applyAllocationAutomation(new Map<Id, Allocation__c>(allocs).keySet());
        return allocs;
    }

    /** One grant for makeGrantAllocations: its type, allocated funds, Relationship Manager and amount. */
    public class GrantAllocSpec {
        public String desiredType;
        public Decimal funds;
        public String guardianName;        // donor Account Guardian (Relationship Manager)
        public Decimal opportunityAmount;  // optional; set via update, like makeOppAllocations
        public GrantAllocSpec(String desiredType, Decimal funds, String guardianName, Decimal opportunityAmount) {
            this.desiredType = desiredType;
            this.funds = funds;
            this.guardianName = String.isBlank(guardianName) ? DEFAULT_GUARDIAN : guardianName;
            this.opportunityAmount = opportunityAmount;
        }
    }

    /**
     * Bulk form of makeOppAllocations for several grants, each with its OWN donor Account,
     * Guardian and optional Opportunity Amount, all allocated directly to one Budget Line.
     * Every object is inserted in ONE statement, so DLRS and org automation run once per object
     * rather than once per grant (keeps multi-grant fixtures inside the SOQL governor limit).
     */
    public static List<Allocation__c> makeGrantAllocations(List<GrantAllocSpec> specs, Id budgetLineId,
            String country, String businessUnit) {
        Database.DMLOptions dml = new Database.DMLOptions();
        dml.duplicateRuleHeader.allowSave = true;

        List<Contact> newGuardians = new List<Contact>();
        for (GrantAllocSpec sp : specs) {
            if (!guardiansByName.containsKey(sp.guardianName)) {
                Contact c = new Contact(LastName = sp.guardianName);
                guardiansByName.put(sp.guardianName, c);
                newGuardians.add(c);
            }
        }
        if (!newGuardians.isEmpty()) { Database.insert(newGuardians, dml); }

        Id rt = businessAccountRecordTypeId();
        List<Account> accounts = new List<Account>();
        for (GrantAllocSpec sp : specs) {
            donorCounter++;
            Account a = new Account(
                Name = 'HR Grant Donor ' + donorCounter, Type = 'Foundation',
                Account_Guardian__c = guardiansByName.get(sp.guardianName).Id,
                BillingCity = 'Nairobi', BillingCountry = 'Kenya');
            if (rt != null) { a.RecordTypeId = rt; }
            accounts.add(a);
        }
        Database.insert(accounts, dml);

        List<Opportunity> opps = new List<Opportunity>();
        for (Integer i = 0; i < specs.size(); i++) {
            opps.add(new Opportunity(
                Name = 'HR GRANT OPP ' + i, AccountId = accounts[i].Id,
                StageName = 'Negotiation', CloseDate = Date.newInstance(2027, 6, 1)));
        }
        insert opps;
        for (Integer i = 0; i < specs.size(); i++) {
            opps[i].Probability = probabilityFor(specs[i].desiredType);
            if (specs[i].opportunityAmount != null) { opps[i].Amount = specs[i].opportunityAmount; }
        }
        update opps;

        List<GiftCommitment> gcs = new List<GiftCommitment>();
        for (Integer i = 0; i < specs.size(); i++) {
            gcs.add(new GiftCommitment(
                Name = 'HR GRANT GC ' + i, DonorId = accounts[i].Id,
                OpportunityId = opps[i].Id, Status = 'Active'));
        }
        insert gcs;

        List<Restriction__c> restrs = new List<Restriction__c>();
        for (Integer i = 0; i < specs.size(); i++) {
            restrs.add(new Restriction__c(
                Gift_Commitment__c = gcs[i].Id,
                Restriction_Country__c = country,
                Business_Unit__c = businessUnit,
                Sub_Unit__c = 'N/A', Cost_Type__c = 'N/A', Department_Name__c = 'N/A',
                Cost_Category__c = 'N/A', Line_Item__c = 'N/A',
                Incremental_Funds__c = 'No', Is_this_a_grant_to_a_sub_grantee__c = 'No'));
        }
        insert restrs;

        Fund__c fund = new Fund__c(Name = FY);
        insert fund;

        List<Allocation__c> allocs = new List<Allocation__c>();
        for (Integer i = 0; i < specs.size(); i++) {
            allocs.add(new Allocation__c(
                Restriction__c = restrs[i].Id, Fund__c = fund.Id,
                Funds_Allocated__c = specs[i].funds, Budget_Line__c = budgetLineId));
        }
        insert allocs;
        applyAllocationAutomation(new Map<Id, Allocation__c>(allocs).keySet());
        return allocs;
    }

    /**
     * One Opportunity allocated across SEVERAL Budget Lines (one allocation per line, same
     * type/amount), for testing that competing-grants sums a grant's exposure once by
     * Opportunity across the whole population.
     */
    public static void makeOppAllocations(String desiredType, List<Id> budgetLineIds, Decimal amountEach,
            String country, String businessUnit) {
        makeOppAllocations(desiredType, budgetLineIds, amountEach, country, businessUnit, null, DEFAULT_GUARDIAN);
    }

    /**
     * As above, plus an optional Opportunity Amount (set via update to avoid the insert-time
     * email flow) and owner, for allocation-coverage / confidence tests. The owner is the
     * Relationship Manager: the name of the donor Account's Guardian Contact.
     */
    public static void makeOppAllocations(String desiredType, List<Id> budgetLineIds, Decimal amountEach,
            String country, String businessUnit, Decimal opportunityAmount, String owner) {
        Account donor = makeDonorAccount('HR Multi Donor', String.isBlank(owner) ? DEFAULT_GUARDIAN : owner);
        Opportunity opp = new Opportunity(
            Name = 'HR MULTI OPP', AccountId = donor.Id, StageName = 'Negotiation',
            CloseDate = Date.newInstance(2027, 6, 1));
        insert opp;
        opp.Probability = probabilityFor(desiredType);
        if (opportunityAmount != null) { opp.Amount = opportunityAmount; }
        update opp;
        GiftCommitment gc = new GiftCommitment(
            Name = 'HR MULTI GC', DonorId = donor.Id, OpportunityId = opp.Id, Status = 'Active');
        insert gc;
        Restriction__c restr = new Restriction__c(
            Gift_Commitment__c = gc.Id, Restriction_Country__c = country, Business_Unit__c = businessUnit,
            Sub_Unit__c = 'N/A', Cost_Type__c = 'N/A', Department_Name__c = 'N/A',
            Cost_Category__c = 'N/A', Line_Item__c = 'N/A',
            Incremental_Funds__c = 'No', Is_this_a_grant_to_a_sub_grantee__c = 'No');
        insert restr;
        Fund__c fund = new Fund__c(Name = FY);
        insert fund;
        List<Allocation__c> allocs = new List<Allocation__c>();
        for (Id blId : budgetLineIds) {
            allocs.add(new Allocation__c(
                Restriction__c = restr.Id, Fund__c = fund.Id,
                Funds_Allocated__c = amountEach, Budget_Line__c = blId));
        }
        insert allocs;
        applyAllocationAutomation(new Map<Id, Allocation__c>(allocs).keySet());
    }

    private static Integer donorCounter = 0;

    /** Default Relationship Manager (Account Guardian name) for factory donors. */
    public static final String DEFAULT_GUARDIAN = 'Test RM';

    // Guardian Contacts created in this transaction, by name (one Contact per Relationship Manager).
    private static Map<String, Contact> guardiansByName = new Map<String, Contact>();

    /** The Guardian Contact with this name (Contact.Name == the given name), created once. */
    public static Contact guardianContact(String guardianName) {
        Contact c = guardiansByName.get(guardianName);
        if (c == null) {
            c = new Contact(LastName = guardianName);
            Database.DMLOptions dml = new Database.DMLOptions();
            dml.duplicateRuleHeader.allowSave = true;
            Database.insert(c, dml);
            guardiansByName.put(guardianName, c);
        }
        return c;
    }

    /** A donor Account that satisfies the org's Account validation rules. */
    public static Account makeDonorAccount(String name) {
        return makeDonorAccount(name, DEFAULT_GUARDIAN);
    }

    /** A donor Account whose Guardian (Relationship Manager) is the named Contact. */
    public static Account makeDonorAccount(String name, String guardianName) {
        donorCounter++;
        String unique = name + ' ' + donorCounter;
        Account a = new Account(
            Name = unique, Type = 'Foundation',
            Account_Guardian__c = guardianContact(guardianName).Id,
            BillingCity = 'Nairobi', BillingCountry = 'Kenya');
        Id rt = businessAccountRecordTypeId();
        if (rt != null) { a.RecordTypeId = rt; }
        // Bypass any Account duplicate rule so multiple test donors can be created in one run.
        Database.DMLOptions dml = new Database.DMLOptions();
        dml.duplicateRuleHeader.allowSave = true;
        Database.insert(a, dml);
        return a;
    }

    /**
     * A donor Account with NO Guardian. The org may require a Guardian on save, so when a
     * Guardian-less insert is rejected we create the Account with a temporary Guardian and
     * delete that Contact, which clears the lookup (no validation rule runs on the clear).
     */
    public static Account makeDonorAccountWithoutGuardian(String name) {
        donorCounter++;
        String unique = name + ' ' + donorCounter;
        Account a = new Account(Name = unique, Type = 'Foundation', BillingCity = 'Nairobi', BillingCountry = 'Kenya');
        Id rt = businessAccountRecordTypeId();
        if (rt != null) { a.RecordTypeId = rt; }
        Database.DMLOptions dml = new Database.DMLOptions();
        dml.duplicateRuleHeader.allowSave = true;
        dml.optAllOrNone = false;
        Database.SaveResult sr = Database.insert(a, dml);
        dml.optAllOrNone = true;
        if (!sr.isSuccess()) {
            Contact temp = new Contact(LastName = unique + ' Temporary Guardian');
            Database.insert(temp, dml);
            a = new Account(Name = unique, Type = 'Foundation', Account_Guardian__c = temp.Id,
                BillingCity = 'Nairobi', BillingCountry = 'Kenya');
            if (rt != null) { a.RecordTypeId = rt; }
            Database.insert(a, dml);
            delete temp;
        }
        return [SELECT Id, Name, Account_Guardian__c FROM Account WHERE Id = :a.Id];
    }

    private static Id businessAccountRecordTypeId() {
        Map<String, Schema.RecordTypeInfo> byName =
            Account.SObjectType.getDescribe().getRecordTypeInfosByDeveloperName();
        Schema.RecordTypeInfo org = byName.get('Organization');
        if (org != null && org.isAvailable()) {
            return org.getRecordTypeId();
        }
        for (Schema.RecordTypeInfo rt : byName.values()) {
            if (rt.isAvailable() && !rt.isMaster()) {
                return rt.getRecordTypeId();
            }
        }
        return null;
    }
}
