/**
 * Tests for PW_IdentitySystem.contactIdsByEmail: when Contacts share an email, sign-in finds the
 * one made first (CreatedDate, then Id), and editing a later one never changes the answer (red team
 * RT-39, IDN-014).
 */
@IsTest(testFor='ApexClass:PW_IdentitySystem')
private class PW_IdentitySystemTest {
    private static final String ANA_EMAIL = 'ana.ruiz@example.org';

    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private static Map<SObjectField, Object> person(String firstName, String lastName, String email) {
        return new Map<SObjectField, Object>{
            Contact.FirstName => firstName,
            Contact.LastName => lastName,
            Contact.Email => email
        };
    }

    @IsTest
    static void theContactMadeFirstWinsBeforeAndAfterTheNewerOneIsEdited() {
        List<Contact> people = PW_TestDataFactory.createContacts(
            new List<Map<SObjectField, Object>>{
                person('Ben', 'Ortiz', 'ANA.RUIZ@example.org'),
                person('Ana', 'Ruiz', ANA_EMAIL)
            }
        );
        Contact later = people[0];
        Contact first = people[1];
        Test.setCreatedDate(first.Id, Datetime.now().addDays(-10));
        Test.setCreatedDate(later.Id, Datetime.now().addDays(-1));

        System.runAs(runner()) {
            Test.startTest();
            Id before = PW_IdentitySystem.contactIdsByEmail(new Set<String>{ ANA_EMAIL }).get(ANA_EMAIL);
            update new Contact(Id = later.Id, LastName = 'Ortiz Edited');
            Id afterEdit = PW_IdentitySystem.contactIdsByEmail(new Set<String>{ ANA_EMAIL }).get(ANA_EMAIL);
            Test.stopTest();

            Assert.areEqual(first.Id, before, 'The Contact made first answers, whatever its case.');
            Assert.areEqual(first.Id, afterEdit, 'Editing the newer Contact changes nothing.');
        }
    }

    @IsTest
    static void contactsMadeAtTheSameTimeFallBackToTheLowestId() {
        List<Contact> people = PW_TestDataFactory.createContacts(
            new List<Map<SObjectField, Object>>{ person('Ana', 'Ruiz', ANA_EMAIL), person('Ben', 'Ortiz', ANA_EMAIL) }
        );
        Datetime made = Datetime.now().addDays(-2);
        Test.setCreatedDate(people[0].Id, made);
        Test.setCreatedDate(people[1].Id, made);
        update new Contact(Id = people[1].Id, LastName = 'Ortiz Edited');

        System.runAs(runner()) {
            Test.startTest();
            Id answer = PW_IdentitySystem.contactIdsByEmail(new Set<String>{ ANA_EMAIL }).get(ANA_EMAIL);
            Test.stopTest();

            Assert.areEqual(people[0].Id, answer, 'A tie on CreatedDate goes to the lowest Id, saved first.');
        }
    }

    @IsTest
    static void oneQueryMapsEachEmailToItsFirstContact() {
        List<Contact> people = PW_TestDataFactory.createContacts(
            new List<Map<SObjectField, Object>>{
                person('Cam', 'Lee', 'shared@example.org'),
                person('Dee', 'Moss', 'shared@example.org'),
                person('Eli', 'Nash', 'SHARED@example.org'),
                person('Fay', 'Oak', 'solo@example.org')
            }
        );
        Test.setCreatedDate(people[0].Id, Datetime.now().addDays(-1));
        Test.setCreatedDate(people[1].Id, Datetime.now().addDays(-3));
        Test.setCreatedDate(people[2].Id, Datetime.now().addDays(-2));

        System.runAs(runner()) {
            Test.startTest();
            Map<String, Id> byEmail = PW_IdentitySystem.contactIdsByEmail(
                new Set<String>{ 'shared@example.org', 'solo@example.org', 'nobody@example.org' }
            );
            Integer queries = Limits.getQueries();
            Test.stopTest();

            Assert.areEqual(1, queries, 'One query answers every email.');
            Assert.areEqual(people[1].Id, byEmail.get('shared@example.org'), 'The oldest of three wins.');
            Assert.areEqual(people[3].Id, byEmail.get('solo@example.org'), 'An unshared email maps to its Contact.');
            Assert.isFalse(byEmail.containsKey('nobody@example.org'), 'An email no Contact has is absent.');
            Assert.areEqual(2, byEmail.size(), 'Only emails with a Contact are in the answer.');
        }
    }

    @IsTest
    static void bulkTwoHundredEmailsTwentySharedInOneQuery() {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        Set<String> emails = new Set<String>();
        for (Integer i = 0; i < 200; i++) {
            String email = 'bulk' + i + '@example.org';
            emails.add(email);
            rows.add(person('First' + i, 'Person' + i, email));
        }
        for (Integer i = 0; i < 20; i++) {
            rows.add(person('Second' + i, 'Other' + i, 'BULK' + i + '@example.org'));
        }
        List<Contact> people = PW_TestDataFactory.createContacts(rows);
        Datetime older = Datetime.now().addDays(-5);
        for (Integer i = 0; i < 20; i++) {
            Test.setCreatedDate(people[i].Id, older);
            Test.setCreatedDate(people[200 + i].Id, Datetime.now().addDays(-1));
        }

        System.runAs(runner()) {
            Test.startTest();
            Map<String, Id> byEmail = PW_IdentitySystem.contactIdsByEmail(emails);
            Integer queries = Limits.getQueries();
            Test.stopTest();

            Assert.areEqual(1, queries, 'One query for 200 emails.');
            Assert.areEqual(200, byEmail.size(), 'Every email maps to one Contact.');
            for (Integer i = 0; i < 20; i++) {
                Assert.areEqual(people[i].Id, byEmail.get('bulk' + i + '@example.org'), 'The first Contact wins.');
            }
        }
    }
}
