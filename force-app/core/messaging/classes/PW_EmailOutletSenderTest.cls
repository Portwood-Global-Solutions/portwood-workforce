/**
 * Tests that every Portwood email goes from the Sender Address (MSG-015, A44): PW_EmailOutlet sets
 * the organization-wide address on sign-in, held, and staff-reply email, with no display name; a
 * blank Sender Address leaves the Salesforce default; a stale one still sends and warns once a day.
 *
 * A scratch org cannot hold a verified organization-wide address without a real inbox, so the
 * address book is a test double (a @TestVisible seam), and a mailbox double catches the messages
 * as the outlet hands them over.
 */
@IsTest(testFor='ApexClass:PW_EmailOutlet')
private class PW_EmailOutletSenderTest {
    private static final String SENDER = 'team@example.org';
    private static final Integer MANY = 200;

    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private static Id fakeSenderId() {
        return OrgWideEmailAddress.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() +
            '000000000001';
    }

    private class AddressBookDouble implements PW_EmailOutlet.AddressBook {
        private final Id answer;
        private Integer lookups = 0;

        AddressBookDouble(Id answer) {
            this.answer = answer;
        }

        /**
         * Answers the Id it was built with.
         * @param address the Sender Address
         * @return the Id, or null for a stale address
         */
        public Id verifiedId(String address) {
            lookups++;
            return address == SENDER ? answer : null;
        }
    }

    private class Catcher implements PW_EmailOutlet.Mailbox {
        private final List<Messaging.SingleEmailMessage> caught = new List<Messaging.SingleEmailMessage>();

        /**
         * Always on, so the outlet hands every message here.
         * @return true
         */
        public Boolean isOn() {
            return true;
        }

        /**
         * Keeps the messages as the outlet handed them over.
         * @param messages the email
         */
        public void keep(List<Messaging.SingleEmailMessage> messages) {
            caught.addAll(messages);
        }
    }

    private static Catcher catchMail(String senderSetting, Id answer) {
        Catcher catcher = new Catcher();
        PW_EmailOutlet.scratchOrg = true;
        PW_EmailOutlet.mailbox = catcher;
        PW_EmailOutlet.senderSettingOverride = senderSetting;
        PW_EmailOutlet.addressBook = new AddressBookDouble(answer);
        return catcher;
    }

    private static Messaging.SingleEmailMessage signInEmail() {
        Messaging.SingleEmailMessage message = new Messaging.SingleEmailMessage();
        message.setToAddresses(new List<String>{ 'ava.reed@example.org' });
        message.setSubject('Your sign-in code');
        message.setPlainTextBody('Code');
        return message;
    }

    private static List<PW_Message__c> wave(Integer count) {
        return PW_TestDataFactoryEngagement.message()
            .withContact(PW_TestDataFactory.contact().insertOne().Id)
            .put('PW_Email_Address__c', 'ava.reed@example.org')
            .put('PW_Subject__c', 'You are on Saturday Sort')
            .put('PW_Body__c', 'See you there.')
            .insertMany(count);
    }

    private static Integer warnings() {
        Test.getEventBus().deliver();
        Integer found = 0;
        for (PW_Error_Log__c log : [SELECT PW_Message__c FROM PW_Error_Log__c WITH SYSTEM_MODE LIMIT 100]) {
            found += log.PW_Message__c == PW_EmailOutlet.STALE_SENDER ? 1 : 0;
        }
        return found;
    }

    private static void assertFromSender(List<Messaging.SingleEmailMessage> messages, String what) {
        Assert.isFalse(messages.isEmpty(), what + ' sent something');
        for (Messaging.SingleEmailMessage message : messages) {
            Assert.areEqual(fakeSenderId(), message.getOrgWideEmailAddressId(), what + ' goes from the Sender Address');
            Assert.isNull(message.getSenderDisplayName(), what + ' has no display name with the Sender Address');
        }
    }

    @IsTest
    static void signInEmailGoesFromTheSenderAddress() {
        Catcher catcher = catchMail(SENDER, fakeSenderId());
        System.runAs(runner()) {
            Test.startTest();
            PW_MagicLinkEmailJob.send(new List<Messaging.SingleEmailMessage>{ signInEmail() });
            Test.stopTest();
        }
        Assert.areEqual(1, catcher.caught.size(), 'One sign-in email');
        assertFromSender(catcher.caught, 'Sign-in email');
    }

    @IsTest
    static void heldEmailGoesFromTheSenderAddressInsteadOfTheOrgName() {
        Catcher catcher = catchMail(SENDER, fakeSenderId());
        List<PW_Message__c> messages = wave(MANY);
        Integer sent;
        Integer queries;
        System.runAs(runner()) {
            Test.startTest();
            sent = PW_HeldSendJob.deliver(messages);
            queries = Limits.getQueries();
            Test.stopTest();
        }
        Assert.areEqual(MANY, sent, 'Every Message went out');
        Assert.areEqual(MANY, catcher.caught.size(), 'All 200 were handed over');
        assertFromSender(catcher.caught, 'Held email');
        Assert.isTrue(queries <= 1, 'The sender is chosen once for the whole release');
    }

    @IsTest
    static void aStaffReplyGoesFromTheSenderAddress() {
        Catcher catcher = catchMail(SENDER, fakeSenderId());
        Contact ava = PW_TestDataFactory.contact().put('FirstName', 'Ava').put('LastName', 'Reed').insertOne();
        PW_Message__c question = PW_TestDataFactoryEngagement.message()
            .withContact(ava.Id)
            .put('PW_Direction__c', 'Inbound')
            .put('PW_Status__c', 'Received')
            .put('PW_Sent_At__c', Datetime.now())
            .put('PW_Body__c', 'Can I bring my son?')
            .put('PW_Thread_Ref__c', 'T-1')
            .insertOne();
        PW_StaffReplyDto reply = new PW_StaffReplyDto();
        reply.contactId = ava.Id;
        reply.inReplyToId = question.Id;
        reply.bodyText = 'Yes, if he is 12 or older.';
        System.runAs(runner()) {
            Test.startTest();
            new PW_MessagingInboxService().replyToVolunteer(reply);
            Test.stopTest();
        }
        Assert.areEqual(1, catcher.caught.size(), 'One reply');
        assertFromSender(catcher.caught, 'A staff reply');
    }

    @IsTest
    static void aBlankSenderAddressLeavesTheDefaultAndTheOrgName() {
        AddressBookDouble book = new AddressBookDouble(fakeSenderId());
        Catcher catcher = catchMail('', null);
        PW_EmailOutlet.addressBook = book;
        System.runAs(runner()) {
            Test.startTest();
            Messaging.SingleEmailMessage held = PW_HeldSendJob.toEmail(
                new PW_Message__c(PW_Email_Address__c = 'ana@example.org', PW_Subject__c = 'Hi', PW_Body__c = 'Hi'),
                null,
                'Food Bank'
            );
            PW_EmailOutlet.send(new List<Messaging.SingleEmailMessage>{ held, signInEmail() });
            Test.stopTest();
        }
        Assert.areEqual(0, book.lookups, 'A blank Sender Address looks nothing up');
        for (Messaging.SingleEmailMessage message : catcher.caught) {
            Assert.isNull(message.getOrgWideEmailAddressId(), 'Mail goes from the Salesforce default');
        }
        Assert.areEqual('Food Bank', catcher.caught[0].getSenderDisplayName(), 'Held email keeps the Org Display Name');
        Assert.areEqual(0, warnings(), 'A blank Sender Address is not a problem');
    }

    @IsTest
    static void aStaleSenderAddressStillSendsAndWarnsOnceADay() {
        Catcher catcher = catchMail('gone@example.org', fakeSenderId());
        System.runAs(runner()) {
            Test.startTest();
            PW_EmailOutlet.send(new List<Messaging.SingleEmailMessage>{ signInEmail() });
            // A later transaction the same day looks again and still warns no more.
            PW_EmailOutlet.senderChosen = false;
            PW_EmailOutlet.send(new List<Messaging.SingleEmailMessage>{ signInEmail() });
            Test.stopTest();
        }
        Assert.areEqual(2, catcher.caught.size(), 'Both emails still went out');
        for (Messaging.SingleEmailMessage message : catcher.caught) {
            Assert.isNull(message.getOrgWideEmailAddressId(), 'A stale address falls back to the default');
        }
        Assert.areEqual(1, warnings(), 'One warning a day');
        PW_Error_Log__c log = [SELECT PW_Message__c FROM PW_Error_Log__c WITH SYSTEM_MODE LIMIT 1];
        Assert.isFalse(log.PW_Message__c.contains('@'), 'The warning names no address');
        Assert.isFalse(log.PW_Message__c.contains('sign-in code'), 'The warning holds no subject');
    }

    @IsTest
    static void theRealAddressBookTakesOnlyAVerifiedAddress() {
        Id found;
        System.runAs(runner()) {
            found = new PW_EmailOutlet.OrgAddressBook().verifiedId('nobody@example.invalid');
        }
        Assert.isNull(found, 'No organization-wide address, no sender');
    }
}
