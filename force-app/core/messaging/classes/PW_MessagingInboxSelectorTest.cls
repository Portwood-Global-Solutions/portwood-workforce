/**
 * Tests for PW_MessagingInboxSelector: the staff inbox reads run in user mode and keep each
 * message with its own Contact.
 */
@IsTest(testFor='ApexClass:PW_MessagingInboxSelector')
private class PW_MessagingInboxSelectorTest {
    private static User coordinator() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
    }

    @IsTest
    static void readsConversationsNewestFirstAndOnlySentOrReceived() {
        User casey = coordinator();
        Contact ava;
        System.runAs(casey) {
            ava = PW_TestDataFactory.createContacts(1)[0];
            PW_TestDataFactoryEngagement.message()
                .withContact(ava.Id)
                .put('PW_Status__c', 'Sent')
                .put('PW_Sent_At__c', Datetime.now().addHours(-1))
                .insertOne();
            PW_TestDataFactoryEngagement.message()
                .withContact(ava.Id)
                .put('PW_Status__c', 'Received')
                .put('PW_Direction__c', 'Inbound')
                .put('PW_Sent_At__c', Datetime.now())
                .insertOne();
            PW_TestDataFactoryEngagement.message().withContact(ava.Id).put('PW_Status__c', 'Queued').insertOne();
        }
        System.runAs(casey) {
            List<PW_Message__c> found = new PW_MessagingInboxSelector().selectRecentConversations(null, 10);
            Assert.areEqual(2, found.size(), 'Held messages are not part of a conversation');
            Assert.areEqual('Inbound', found[0].PW_Direction__c, 'The newest message comes first');
        }
    }

    @IsTest
    static void readsAMessageOnlyWithItsOwnContact() {
        User casey = coordinator();
        List<Contact> people;
        PW_Message__c note;
        System.runAs(casey) {
            people = PW_TestDataFactory.createContacts(2);
            note = PW_TestDataFactoryEngagement.message().withContact(people[0].Id).insertOne();
        }
        System.runAs(casey) {
            PW_MessagingInboxSelector selector = new PW_MessagingInboxSelector();
            Assert.areEqual(
                note.Id,
                selector.selectOfContact(note.Id, people[0].Id).Id,
                'The message is found with its Contact'
            );
            Assert.isNull(
                selector.selectOfContact(note.Id, people[1].Id),
                'The message is not found with another Contact'
            );
            Contact found = new PW_MessagingInboxSelector.Contacts().selectOne(people[0].Id);
            Assert.areEqual(people[0].Email, found.Email, 'The Contact is read with its email');
            Assert.isNull(
                new PW_MessagingInboxSelector.Contacts().selectOne(note.Id),
                'An Id that is not a Contact finds nothing'
            );
        }
    }
}
