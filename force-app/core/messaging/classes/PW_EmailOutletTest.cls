/**
 * Tests PW_EmailOutlet, the one way Portwood email leaves (MSG-014): it sends through Salesforce and
 * answers one result per message, and it hands email to a scratch mailbox only in a scratch org
 * whose mailbox is on. The org check is answered through its @TestVisible seam; the mailbox is a
 * double, since the real one lives only in force-app/scratch-only.
 */
@IsTest(testFor='ApexClass:PW_EmailOutlet')
private class PW_EmailOutletTest {
    private static final Integer MANY = 200;

    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private class MailboxDouble implements PW_EmailOutlet.Mailbox {
        private final Boolean switchedOn;
        private final List<Messaging.SingleEmailMessage> kept = new List<Messaging.SingleEmailMessage>();
        private Integer saves = 0;

        MailboxDouble(Boolean switchedOn) {
            this.switchedOn = switchedOn;
        }

        /**
         * Whether the double keeps mail.
         * @return the switch it was built with
         */
        public Boolean isOn() {
            return switchedOn;
        }

        /**
         * Keeps the messages in memory and counts the save.
         * @param messages the email
         */
        public void keep(List<Messaging.SingleEmailMessage> messages) {
            saves++;
            kept.addAll(messages);
        }
    }

    private static Messaging.SingleEmailMessage email(String address) {
        Messaging.SingleEmailMessage message = new Messaging.SingleEmailMessage();
        if (address != null) {
            message.setToAddresses(new List<String>{ address });
        }
        message.setSubject('Your sign-in code');
        message.setPlainTextBody('Hello');
        message.setSaveAsActivity(false);
        return message;
    }

    private static List<Messaging.SingleEmailMessage> emails(Integer count) {
        List<Messaging.SingleEmailMessage> messages = new List<Messaging.SingleEmailMessage>();
        for (Integer index = 0; index < count; index++) {
            messages.add(email('volunteer' + index + '@example.com'));
        }
        return messages;
    }

    @IsTest
    static void sendsThroughSalesforceAndAnswersOneResultPerMessage() {
        PW_EmailOutlet.scratchOrg = false;
        List<PW_EmailOutlet.Result> results;
        Integer invocations;
        System.runAs(runner()) {
            Test.startTest();
            results = PW_EmailOutlet.send(new List<Messaging.SingleEmailMessage>{ email(null) });
            invocations = Limits.getEmailInvocations();
            Test.stopTest();
        }
        Assert.areEqual(1, invocations, 'The email went to Messaging.sendEmail');
        Assert.areEqual(1, results.size(), 'One result per message');
        Assert.isFalse(results[0].sent, 'Salesforce refuses an email with no recipient');
        Assert.isTrue(String.isNotBlank(results[0].error), 'The refused message says why');
    }

    @IsTest
    static void sendsNothingForNoMessages() {
        System.runAs(runner()) {
            Assert.areEqual(0, PW_EmailOutlet.send(null).size(), 'No messages, no results');
            Assert.areEqual(
                0,
                PW_EmailOutlet.send(new List<Messaging.SingleEmailMessage>()).size(),
                'An empty list answers nothing'
            );
            Assert.areEqual(0, Limits.getEmailInvocations(), 'Nothing was sent');
        }
    }

    @IsTest
    static void aProductionOrSandboxOrgSendsEvenWithTheMailboxPresentAndOn() {
        MailboxDouble mailbox = new MailboxDouble(true);
        PW_EmailOutlet.scratchOrg = false;
        PW_EmailOutlet.mailbox = mailbox;
        Boolean keeps;
        Integer invocations;
        System.runAs(runner()) {
            Test.startTest();
            keeps = PW_EmailOutlet.keepsMail();
            PW_EmailOutlet.send(new List<Messaging.SingleEmailMessage>{ email(null) });
            invocations = Limits.getEmailInvocations();
            Test.stopTest();
        }
        Assert.isFalse(keeps, 'Only a scratch org keeps mail');
        Assert.areEqual(1, invocations, 'The email went out through Salesforce');
        Assert.areEqual(0, mailbox.kept.size(), 'The mailbox kept nothing');
    }

    @IsTest
    static void aScratchOrgWithTheMailboxOnKeepsTwoHundredInOneSaveAndUsesNoAllowance() {
        MailboxDouble mailbox = new MailboxDouble(true);
        PW_EmailOutlet.scratchOrg = true;
        PW_EmailOutlet.mailbox = mailbox;
        List<PW_EmailOutlet.Result> results;
        Integer invocations;
        System.runAs(runner()) {
            Test.startTest();
            // Far past any org's daily allowance: reserving it would throw if it reached Salesforce.
            PW_EmailOutlet.reserve(1000000);
            results = PW_EmailOutlet.send(emails(MANY));
            invocations = Limits.getEmailInvocations();
            Test.stopTest();
        }
        Assert.areEqual(0, invocations, 'No email went to Salesforce');
        Assert.areEqual(1, mailbox.saves, 'The mailbox kept the wave in one save');
        Assert.areEqual(MANY, mailbox.kept.size(), 'The mailbox kept every message');
        Assert.areEqual(MANY, results.size(), 'One result per message');
        for (PW_EmailOutlet.Result result : results) {
            Assert.isTrue(result.sent && result.error == null, 'A kept message counts as sent');
        }
    }

    @IsTest
    static void aScratchOrgWithTheMailboxOffSendsRealEmail() {
        MailboxDouble mailbox = new MailboxDouble(false);
        PW_EmailOutlet.scratchOrg = true;
        PW_EmailOutlet.mailbox = mailbox;
        Integer invocations;
        System.runAs(runner()) {
            Test.startTest();
            PW_EmailOutlet.send(new List<Messaging.SingleEmailMessage>{ email(null) });
            invocations = Limits.getEmailInvocations();
            Test.stopTest();
        }
        Assert.areEqual(1, invocations, 'With the mailbox off, the email goes out');
        Assert.areEqual(0, mailbox.kept.size(), 'The mailbox kept nothing');
    }

    @IsTest
    static void aScratchOrgWithNoMailboxSwitchedOnSends() {
        // The real class may be present in a scratch org, but its switch is off in a test (setting
        // data is not visible), and in a packaged org the class does not exist.
        PW_EmailOutlet.scratchOrg = true;
        Integer invocations;
        System.runAs(runner()) {
            Test.startTest();
            PW_EmailOutlet.send(new List<Messaging.SingleEmailMessage>{ email(null) });
            invocations = Limits.getEmailInvocations();
            Test.stopTest();
        }
        Assert.areEqual(1, invocations, 'The email goes out');
    }

    @IsTest
    static void theOrgCheckTrustsOnlyFieldsSalesforceSets() {
        Datetime expires = Datetime.now().addDays(7);
        Organization org = [SELECT IsSandbox, TrialExpirationDate FROM Organization WITH SYSTEM_MODE LIMIT 1];
        Boolean read;
        System.runAs(runner()) {
            read = PW_EmailOutlet.isScratchOrg();
        }
        Assert.isTrue(PW_EmailOutlet.isScratch(true, expires), 'A sandbox-type org that expires is a scratch org');
        Assert.isFalse(PW_EmailOutlet.isScratch(true, null), 'A sandbox never keeps mail');
        Assert.isFalse(PW_EmailOutlet.isScratch(false, expires), 'A production trial never keeps mail');
        Assert.isFalse(PW_EmailOutlet.isScratch(false, null), 'A production org never keeps mail');
        Assert.isFalse(PW_EmailOutlet.isScratch(null, null), 'An unknown org never keeps mail');
        Assert.areEqual(
            PW_EmailOutlet.isScratch(org.IsSandbox, org.TrialExpirationDate),
            read,
            'The check reads the Organization row and nothing a user can set'
        );
    }

    @IsTest
    static void aRefusalWithNoReasonStillSaysItWasNotSent() {
        System.runAs(runner()) {
            Assert.areEqual(PW_EmailOutlet.NOT_SENT, PW_EmailOutlet.errorOf(null), 'No errors still gives a reason');
            Assert.areEqual(
                PW_EmailOutlet.NOT_SENT,
                PW_EmailOutlet.errorOf(new List<Messaging.SendEmailError>()),
                'An empty error list still gives a reason'
            );
        }
    }

    @IsTest
    static void aWaveOfTwoHundredThroughTheHeldSendJobLandsInTheMailboxInOneSave() {
        MailboxDouble mailbox = new MailboxDouble(true);
        PW_EmailOutlet.scratchOrg = true;
        PW_EmailOutlet.mailbox = mailbox;
        Contact ava = PW_TestDataFactory.contact().insertOne();
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Integer index = 0; index < MANY; index++) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Message__c.PW_Contact__c => ava.Id,
                    PW_Message__c.PW_Email_Address__c => 'ava' +
                    index +
                    '@example.org',
                    PW_Message__c.PW_Subject__c => 'You are on Saturday Sort',
                    PW_Message__c.PW_Body__c => 'See you there.'
                }
            );
        }
        List<PW_Message__c> wave = PW_TestDataFactoryEngagement.message().insertRows(rows);
        Integer sent;
        Integer invocations;
        System.runAs(runner()) {
            Test.startTest();
            sent = PW_HeldSendJob.deliver(wave);
            invocations = Limits.getEmailInvocations();
            Test.stopTest();
        }
        Assert.areEqual(MANY, sent, 'Every Message counts as sent');
        Assert.areEqual(1, mailbox.saves, 'The wave lands in the mailbox in one save');
        Assert.areEqual(MANY, mailbox.kept.size(), 'The mailbox kept all 200');
        Assert.areEqual(0, invocations, 'None of the org daily email was used');
        Assert.areEqual(
            MANY,
            [SELECT COUNT() FROM PW_Message__c WHERE PW_Status__c = 'Sent' WITH SYSTEM_MODE],
            'Each Message is marked Sent'
        );
    }
}
