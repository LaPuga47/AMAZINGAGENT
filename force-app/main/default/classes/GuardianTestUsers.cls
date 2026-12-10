/**
 * GuardianTestUsers — test-only users for access regression tests. The minimum-access user
 * has no object permissions on Account, Contact or the funding objects, so user-mode code
 * must neither expose Guardian names nor financial figures to them.
 */
@isTest
public class GuardianTestUsers {

    public static User minimumAccessUser() {
        List<Profile> p = [SELECT Id FROM Profile WHERE Name = 'Minimum Access - Salesforce' LIMIT 1];
        System.assert(!p.isEmpty(), 'Standard profile "Minimum Access - Salesforce" is required for access tests');
        String unique = String.valueOf(Crypto.getRandomInteger()).replace('-', '') + System.currentTimeMillis();
        User u = new User(
            ProfileId = p[0].Id,
            LastName = 'Headroom NoAccess',
            Alias = 'hrnoacc',
            Email = 'headroom.noaccess@example.com',
            Username = 'headroom.noaccess.' + unique + '@example.com',
            TimeZoneSidKey = 'Africa/Nairobi',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US');
        // Setup-object DML in its own runAs context avoids MIXED_DML with the test's data.
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert u;
        }
        return u;
    }
}
