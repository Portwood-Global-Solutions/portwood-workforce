/**
 * Tests for PW_PortalSessionTriggerHandler: every new portal session is bound to its Contact and
 * that Contact's email address, whoever saves it.
 */
@IsTest(testFor='ApexClass:PW_PortalSessionTriggerHandler, ApexTrigger:PW_PortalSessionTrigger')
private class PW_PortalSessionTriggerHandlerTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    @IsTest
    static void bindsTwoHundredSessionsToTheirContactsAndAddresses() {
        System.runAs(runner()) {
            List<Contact> contacts = PW_TestDataFactory.createContacts(200);
            List<Map<Schema.SObjectField, Object>> rows = new List<Map<Schema.SObjectField, Object>>();
            for (Contact person : contacts) {
                rows.add(
                    new Map<Schema.SObjectField, Object>{
                        PW_Portal_Session__c.PW_Contact__c => person.Id,
                        PW_Portal_Session__c.PW_Issued_Contact_Id__c => 'forged',
                        PW_Portal_Session__c.PW_Email_Digest__c => 'forged'
                    }
                );
            }
            Test.startTest();
            PW_TestDataFactory.createPortalSessions(rows);
            Test.stopTest();
            Map<Id, Contact> byId = new Map<Id, Contact>(contacts);
            for (PW_Portal_Session__c session : [
                SELECT PW_Contact__c, PW_Issued_Contact_Id__c, PW_Email_Digest__c
                FROM PW_Portal_Session__c
                WITH SYSTEM_MODE
            ]) {
                Assert.areEqual(
                    String.valueOf(session.PW_Contact__c),
                    session.PW_Issued_Contact_Id__c,
                    'Bound to its Contact'
                );
                Assert.areEqual(
                    PW_Digest.sha256Hex(PW_Digest.normalizeEmail(byId.get(session.PW_Contact__c).Email)),
                    session.PW_Email_Digest__c,
                    'Bound to its Contact\'s current address, whatever the caller set'
                );
            }
        }
    }

    @IsTest
    static void aSessionWithNoContactIsLeftUnbound() {
        System.runAs(runner()) {
            PW_Portal_Session__c session = PW_TestDataFactory.createPortalSessions(
                new List<Map<Schema.SObjectField, Object>>{
                    new Map<Schema.SObjectField, Object>{ PW_Portal_Session__c.PW_Contact__c => null }
                }
            )[0];
            PW_Portal_Session__c saved = [
                SELECT PW_Issued_Contact_Id__c, PW_Email_Digest__c
                FROM PW_Portal_Session__c
                WHERE Id = :session.Id
                WITH SYSTEM_MODE
            ];
            Assert.isNull(saved.PW_Issued_Contact_Id__c, 'No Contact, no binding');
            Assert.isNull(saved.PW_Email_Digest__c, 'No Contact, no address');
        }
    }
}
