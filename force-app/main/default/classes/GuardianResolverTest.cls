/**
 * GuardianResolverTest — the Relationship Manager lookup (donor Account Guardian): present,
 * absent, null input, inaccessible (FLS seam and a real low-access user), bulk single-query
 * behavior and the per-transaction cache.
 */
@isTest
private class GuardianResolverTest {

    @isTest
    static void accountWithGuardianReturnsName() {
        Account a = HeadroomTestData.makeDonorAccount('GR Donor', 'RM Alpha');
        Test.startTest();
        String name = GuardianResolver.nameFor(a.Id);
        Test.stopTest();
        System.assertEquals('RM Alpha', name);
    }

    @isTest
    static void accountWithoutGuardianIsOmitted() {
        Account a = HeadroomTestData.makeDonorAccountWithoutGuardian('GR No Guardian');
        System.assertEquals(null, a.Account_Guardian__c, 'fixture has no Guardian');
        Test.startTest();
        Map<Id, String> names = GuardianResolver.namesByAccountId(new Set<Id>{ a.Id });
        Test.stopTest();
        System.assert(names.isEmpty(), 'no Guardian -> no entry, never a fabricated name: ' + names);
        System.assertEquals(null, GuardianResolver.nameFor(a.Id));
    }

    @isTest
    static void nullAndEmptyInputsAreSafe() {
        Integer before = Limits.getQueries();
        System.assertEquals(null, GuardianResolver.nameFor(null));
        System.assert(GuardianResolver.namesByAccountId(null).isEmpty());
        System.assert(GuardianResolver.namesByAccountId(new Set<Id>()).isEmpty());
        System.assert(GuardianResolver.namesByAccountId(new Set<Id>{ null }).isEmpty(),
            'an Opportunity without an Account has no Guardian');
        System.assertEquals(before, Limits.getQueries(), 'no query for empty input');
    }

    @isTest
    static void inaccessibleGuardianSkipsLookup() {
        Account a = HeadroomTestData.makeDonorAccount('GR Hidden', 'RM Hidden');
        GuardianResolver.forceInaccessible = true;
        Test.startTest();
        Integer before = Limits.getQueries();
        Map<Id, String> names = GuardianResolver.namesByAccountId(new Set<Id>{ a.Id });
        Integer used = Limits.getQueries() - before;
        Test.stopTest();
        System.assert(names.isEmpty(), 'inaccessible Guardian is never returned');
        System.assertEquals(0, used, 'no query is issued without access');
    }

    @isTest
    static void bulkUsesOneQueryAndCaches() {
        Set<Id> ids = new Set<Id>();
        for (Integer i = 0; i < 20; i++) {
            ids.add(HeadroomTestData.makeDonorAccount('GR Bulk', Math.mod(i, 2) == 0 ? 'RM Even' : 'RM Odd').Id);
        }
        Test.startTest();
        Integer before = Limits.getQueries();
        Map<Id, String> names = GuardianResolver.namesByAccountId(ids);
        Integer firstCall = Limits.getQueries() - before;
        before = Limits.getQueries();
        Map<Id, String> again = GuardianResolver.namesByAccountId(ids);
        Integer secondCall = Limits.getQueries() - before;
        Test.stopTest();
        System.assertEquals(20, names.size());
        System.assertEquals(1, firstCall, 'one bulk query for every Account');
        System.assertEquals(0, secondCall, 'served from the per-transaction cache');
        System.assertEquals(names, again);
        System.assertEquals(new Set<String>{ 'RM Even', 'RM Odd' }, new Set<String>(names.values()));
    }

    @isTest
    static void lowAccessUserGetsNoGuardianAndNoError() {
        Account a = HeadroomTestData.makeDonorAccount('GR Restricted', 'RM Restricted');
        User u = GuardianTestUsers.minimumAccessUser();
        Map<Id, String> names;
        Test.startTest();
        System.runAs(u) {
            names = GuardianResolver.namesByAccountId(new Set<Id>{ a.Id });
        }
        Test.stopTest();
        System.assert(names.isEmpty(), 'a user who cannot read the Account/Guardian sees no RM: ' + names);
    }
}
