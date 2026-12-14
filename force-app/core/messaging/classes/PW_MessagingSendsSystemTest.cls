/**
 * Tests for PW_MessagingSendsSystem.
 */
@IsTest(testFor='ApexClass:PW_MessagingSendsSystem')
private class PW_MessagingSendsSystemTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    @IsTest
    static void readsRecipientsAndSavesMessages() {
        System.runAs(runner()) {
            Contact ava = PW_TestDataFactory.createContacts(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{ Contact.Email => 'ava@example.org' }
                }
            )[0];
            Test.startTest();
            Map<Id, Contact> contacts = PW_MessagingSendsSystem.contactsForSend(new Set<Id>{ ava.Id });
            Map<Id, User> users = PW_MessagingSendsSystem.usersForSend(new Set<Id>{ UserInfo.getUserId() });
            List<Database.SaveResult> saved = PW_MessagingSendsSystem.insertMessages(
                new List<PW_Message__c>{
                    new PW_Message__c(
                        PW_Contact__c = ava.Id,
                        PW_Direction__c = 'Outbound',
                        PW_Channel__c = 'Email',
                        PW_Status__c = 'Queued',
                        PW_Email_Address__c = 'ava@example.org'
                    )
                }
            );
            Set<Id> ids = new Set<Id>{ saved[0].getId() };
            Integer queuedBefore = PW_MessagingSendsSystem.queuedMessages(ids).size();
            PW_MessagingSendsSystem.saveDelivery(
                new List<PW_Message__c>{ new PW_Message__c(Id = saved[0].getId(), PW_Status__c = 'Sent') }
            );
            Integer queuedAfter = PW_MessagingSendsSystem.queuedMessages(ids).size();
            Test.stopTest();
            Assert.areEqual('ava@example.org', contacts.get(ava.Id).Email, 'The address is read');
            Assert.isTrue(users.containsKey(UserInfo.getUserId()), 'An active User is read');
            Assert.isTrue(saved[0].isSuccess(), 'The Message is saved');
            Assert.areEqual(1, queuedBefore, 'A Queued Message is found');
            Assert.areEqual(0, queuedAfter, 'A sent Message is not found again');
        }
    }

    @IsTest
    static void emptyInputsReadNothing() {
        System.runAs(runner()) {
            Assert.areEqual(0, PW_MessagingSendsSystem.contactsForSend(null).size(), 'No Contacts');
            Assert.areEqual(0, PW_MessagingSendsSystem.usersForSend(new Set<Id>()).size(), 'No Users');
            Assert.areEqual(0, PW_MessagingSendsSystem.queuedMessages(null).size(), 'No Messages');
            PW_MessagingSendsSystem.saveDelivery(new List<PW_Message__c>());
            Assert.isNull(PW_MessagingSendsSystem.senderAddressId(null), 'No sender address set');
            Assert.isNull(
                PW_MessagingSendsSystem.senderAddressId('nobody@example.invalid'),
                'An unknown sender address is ignored'
            );
        }
    }
}
