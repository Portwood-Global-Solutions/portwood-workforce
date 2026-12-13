/**
 * Tests for PW_MessagingPreferencesSelector: staff read volunteers' preferences in user mode.
 */
@IsTest(testFor='ApexClass:PW_MessagingPreferencesSelector')
private class PW_MessagingPreferencesSelectorTest {
    @IsTest
    static void readsPreferencesTheUserMaySee() {
        User casey = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
        User una = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        Contact ava;
        System.runAs(casey) {
            ava = PW_TestDataFactory.contact().put('PW_Preferred_Language__c', 'es').insertOne();
        }
        System.runAs(casey) {
            List<Contact> found = new PW_MessagingPreferencesSelector().selectPreferences(new Set<Id>{ ava.Id });
            Assert.areEqual(1, found.size(), 'A coordinator sees the volunteer');
            Assert.areEqual('es', found[0].PW_Preferred_Language__c, 'The preference fields are read');
        }
        System.runAs(una) {
            try {
                Integer seen = new PW_MessagingPreferencesSelector().selectPreferences(new Set<Id>{ ava.Id }).size();
                Assert.areEqual(0, seen, 'A user without Portwood access sees nothing');
            } catch (QueryException error) {
                Assert.isNotNull(error.getMessage(), 'A user without field access is refused');
            }
        }
    }
}
