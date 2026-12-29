/**
 * GuardianResolver — resolves a grant's Relationship Manager for agent responses.
 *
 * The Relationship Manager is the donor Account's Guardian (Opportunity.Account ->
 * Account.Account_Guardian__c, a Contact lookup) — NOT the Opportunity Owner, and NOT the
 * retired Opportunity.Guardian__c text field (which does not exist in every org).
 *
 * Guardian information is OPTIONAL context. It never gates financial analysis:
 *   - an Opportunity without an Account, an Account without a Guardian, or a Guardian the
 *     running user cannot see all resolve to "no Guardian" (absent from the returned map);
 *   - if the user lacks object/field access (Account, Account_Guardian__c, Contact, Contact.Name),
 *     the lookup is skipped entirely — no query is issued, nothing is fabricated;
 *   - a user-mode query failure for this optional lookup is contained here, so the
 *     caller's otherwise-authorized financial answer still completes.
 *
 * Security: `with sharing` + WITH USER_MODE (record sharing, CRUD and FLS enforced). There is
 * no system-mode fallback. Bulk-safe: ONE query per call for all uncached Account Ids, with a
 * per-transaction cache so repeated calls (e.g. one per governed scope) do not re-query.
 * Read-only: no DML.
 */
public with sharing class GuardianResolver {

    // Per-transaction cache: Account Id -> Guardian name (null = resolved as "no Guardian").
    private static Map<Id, String> cache = new Map<Id, String>();

    // Test seam: simulate a user without access to Guardian information.
    @TestVisible private static Boolean forceInaccessible = false;

    /**
     * Guardian names for the given donor Account Ids. Only Accounts with an accessible
     * Guardian appear in the result; null / blank / inaccessible are simply omitted.
     */
    public static Map<Id, String> namesByAccountId(Set<Id> accountIds) {
        Map<Id, String> out = new Map<Id, String>();
        if (accountIds == null || accountIds.isEmpty()) { return out; }

        Set<Id> toQuery = new Set<Id>();
        for (Id aid : accountIds) {
            if (aid == null) { continue; }
            if (cache.containsKey(aid)) {
                if (cache.get(aid) != null) { out.put(aid, cache.get(aid)); }
            } else {
                toQuery.add(aid);
            }
        }
        if (toQuery.isEmpty()) { return out; }

        if (canReadGuardian()) {
            try {
                for (Account a : [
                        SELECT Id, Account_Guardian__r.Name FROM Account
                        WHERE Id IN :toQuery WITH USER_MODE]) {
                    String name = (a.Account_Guardian__r != null) ? a.Account_Guardian__r.Name : null;
                    if (String.isNotBlank(name)) {
                        cache.put(a.Id, name);
                        out.put(a.Id, name);
                    }
                }
            } catch (QueryException e) {
                // Optional context only: a user-mode access failure (e.g. FLS on the Guardian
                // lookup) must not interrupt the analysis. The uncached Accounts resolve to
                // "no Guardian" below; nothing is retried in system mode.
            }
        }
        // Anything not resolved above (not visible, no Guardian, or no access) is "no Guardian".
        for (Id aid : toQuery) {
            if (!cache.containsKey(aid)) { cache.put(aid, null); }
        }
        return out;
    }

    /** Guardian name for one donor Account, or null. Prefer the bulk method in loops. */
    public static String nameFor(Id accountId) {
        if (accountId == null) { return null; }
        return namesByAccountId(new Set<Id>{ accountId }).get(accountId);
    }

    /** CRUD + FLS pre-check, so an unauthorized user never triggers the lookup query. */
    private static Boolean canReadGuardian() {
        if (forceInaccessible) { return false; }
        return Schema.SObjectType.Account.isAccessible()
            && Schema.SObjectType.Account.fields.Account_Guardian__c.isAccessible()
            && Schema.SObjectType.Contact.isAccessible()
            && Schema.SObjectType.Contact.fields.Name.isAccessible();
    }

    @TestVisible private static void resetCache() {
        cache = new Map<Id, String>();
    }
}
