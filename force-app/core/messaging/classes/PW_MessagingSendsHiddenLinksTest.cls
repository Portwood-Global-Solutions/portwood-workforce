/**
 * Tests that sign-in, invite, approve, and verify links never stay in a stored Message, that
 * email address changes are urgent (MSG-001, for IDN-008), and that urgent mail goes only through
 * sendUrgent.
 */
@IsTest(testFor='ApexClass:PW_MessagingSendsService, ApexClass:PW_MessagingHiddenLinks')
private class PW_MessagingSendsHiddenLinksTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    // People whose quiet hours never apply (start equals end), so their email goes out at once.
    private static List<Contact> people(Integer count) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Integer i = 0; i < count; i++) {
            rows.add(
                new Map<SObjectField, Object>{
                    Contact.Email => 'signin' +
                    i +
                    '@example.org',
                    Contact.PW_Preferred_Language__c => Math.mod(i, 2) == 0 ? 'en_US' : 'es',
                    Contact.PW_Quiet_Start_Hour__c => 3,
                    Contact.PW_Quiet_End_Hour__c => 3
                }
            );
        }
        return PW_TestDataFactory.createContacts(rows);
    }

    private static PW_TemplatedSendDto mail(Id contactId, String templateKey, Map<String, String> values) {
        PW_TemplatedSendDto send = new PW_TemplatedSendDto();
        send.contactId = contactId;
        send.templateKey = templateKey;
        send.mergeValues = values;
        return send;
    }

    private static PW_Message__c messageFor(Id messageId) {
        return [SELECT PW_Status__c, PW_Body__c FROM PW_Message__c WHERE Id = :messageId WITH SYSTEM_MODE];
    }

    private static Integer hourNow() {
        PW_Settings__mdt config = PW_Settings__mdt.getInstance('Default');
        String zone = String.isBlank(config?.PW_Default_Time_Zone__c)
            ? UserInfo.getTimeZone().getID()
            : config.PW_Default_Time_Zone__c;
        return Integer.valueOf(PW_MessagingSendsService.nowOverride.format('H', zone));
    }

    private static PW_TemplatedSendDto signInFor(Id contactId, Integer i) {
        return mail(
            contactId,
            'PW_Login_Link',
            new Map<String, String>{
                'loginLink' => 'https://portal.example.org/#k=TOPHIDDEN' + i,
                'loginDigits' => String.valueOf(900000 + i),
                'minutes' => '15'
            }
        );
    }

    @IsTest
    static void hiddenLinksAreNeverStoredForTwoHundredSends() {
        System.runAs(runner()) {
            List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
            List<Contact> volunteers = people(PW_MessagingSendsService.MAX_SENDS);
            for (Integer i = 0; i < volunteers.size(); i++) {
                sends.add(signInFor(volunteers[i].Id, i));
            }
            PW_MessagingSendsService.capacityOverride = 5000;
            Test.startTest();
            List<PW_RecordResultDto> results = PW_MessagingSendsService.sendUrgent(sends);
            Test.stopTest();

            Assert.areEqual(200, results.size(), 'One result per send');
            List<PW_Message__c> stored = [
                SELECT PW_Body__c, PW_Status__c
                FROM PW_Message__c
                WHERE PW_Template_Name__c = 'PW_Login_Link'
                WITH SYSTEM_MODE
            ];
            Assert.areEqual(200, stored.size(), 'Every send is logged');
            for (PW_Message__c message : stored) {
                Assert.isFalse(message.PW_Body__c.contains('TOPHIDDEN'), 'The stored body never holds the link');
                Assert.isFalse(message.PW_Body__c.contains('9000'), 'The stored body never holds the number');
                Assert.isTrue(
                    message.PW_Body__c.contains(System.Label.get('', 'PW_Email_Hidden_Value', 'en_US')) ||
                    message.PW_Body__c.contains(System.Label.get('', 'PW_Email_Hidden_Value', 'es')),
                    'It shows them hidden, in the person\'s language'
                );
                Assert.areNotEqual('Queued', message.PW_Status__c, 'Nothing waits for a release that lacks the link');
            }
            List<Messaging.SingleEmailMessage> emails = PW_HeldSendJob.handedOver ??
                new List<Messaging.SingleEmailMessage>();
            for (Messaging.SingleEmailMessage email : emails) {
                Assert.isTrue(email.getPlainTextBody().contains('TOPHIDDEN'), 'The email itself has the link');
            }
        }
    }

    @IsTest
    static void aHiddenLinkThatWouldWaitFailsInstead() {
        System.runAs(runner()) {
            Contact ava = people(1)[0];
            PW_MessagingSendsService.capacityOverride = 0;
            Test.startTest();
            List<PW_RecordResultDto> results = PW_MessagingSendsService.sendUrgent(
                new List<PW_TemplatedSendDto>{ signInFor(ava.Id, 1) }
            );
            Test.stopTest();
            Assert.isFalse(results[0].success, 'The row fails, so the person can ask again');
            Assert.areEqual(PW_MessagingSendsService.LABEL_DAILY_LIMIT, results[0].errorKey, 'It names the limit');
            PW_Message__c logged = messageFor(results[0].recordId);
            Assert.areEqual('Failed', logged.PW_Status__c, 'It does not wait for a release');
            Assert.isFalse(logged.PW_Body__c.contains('TOPHIDDEN'), 'The link is not stored');
        }
    }

    @IsTest
    static void aHiddenLinkTheJobCouldNotSendFails() {
        System.runAs(runner()) {
            Contact ava = people(1)[0];
            PW_MessagingSendsService.capacityOverride = 0;
            PW_TemplatedSendDto confirmation = mail(
                ava.Id,
                'PW_Shift_Confirmation',
                new Map<String, String>{ 'shiftName' => 'Saturday Sort' }
            );
            Id messageId = new PW_MessagingSendsService()
                    .sendTemplated(new List<PW_TemplatedSendDto>{ confirmation })[0]
                .recordId;
            Test.startTest();
            System.enqueueJob(
                new PW_HeldSendJob.Run(new Set<Id>{ messageId })
                    .withHiddenBodies(new Map<Id, String>{ messageId => 'Tap https://portal.example.org/#k=TOPHIDDEN' })
            );
            Test.stopTest();
            PW_Message__c logged = messageFor(messageId);
            Assert.areNotEqual('Queued', logged.PW_Status__c, 'Sent now or failed, never left for a release');
            Assert.isFalse(logged.PW_Body__c.contains('TOPHIDDEN'), 'The job never saves the full body');
        }
    }

    @IsTest
    static void addressChangesAreUrgent() {
        System.runAs(runner()) {
            PW_MessagingSendsService.nowOverride = Datetime.now();
            Integer hour = hourNow();
            Contact ava = PW_TestDataFactory.createContacts(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        Contact.Email => 'ava@example.org',
                        Contact.HasOptedOutOfEmail => true,
                        Contact.PW_Quiet_Start_Hour__c => hour,
                        Contact.PW_Quiet_End_Hour__c => Math.mod(hour + 1, 24)
                    }
                }
            )[0];
            PW_TemplatedSendDto verify = mail(
                ava.Id,
                'PW_Address_Change_Verify',
                new Map<String, String>{ 'verifyLink' => 'https://x.example.org/#k=TOPHIDDEN', 'minutes' => '30' }
            );
            PW_TemplatedSendDto changed = mail(
                ava.Id,
                'PW_Address_Changed',
                new Map<String, String>{ 'newEmail' => 'ava.new@example.org' }
            );
            PW_MessagingSendsComposer composer = new PW_MessagingSendsComposer(
                new List<PW_TemplatedSendDto>{ verify, changed },
                PW_MessagingSendsService.nowOverride
            );
            PW_MessagingSendsComposer.Composed verifyMail = composer.compose(verify);
            PW_MessagingSendsComposer.Composed changedMail = composer.compose(changed);
            Assert.isTrue(verifyMail.sendNow, 'No quiet hours and no opt-out for the verify link');
            Assert.isTrue(changedMail.sendNow, 'Nor for the notice that the address changed');
            Assert.isTrue(verifyMail.hiddenBody.contains('TOPHIDDEN'), 'The email has the link');
            Assert.isFalse(verifyMail.message.PW_Body__c.contains('TOPHIDDEN'), 'The record does not');
            Assert.isNull(changedMail.hiddenBody, 'Nothing hidden, so nothing kept apart');
            Assert.isTrue(PW_MessagingHiddenLinks.hides('actionKey'), 'One-click keys are hidden');
            Assert.isTrue(PW_MessagingHiddenLinks.hides('cancelLink'), 'Reminder cancel links are hidden');
            Assert.isTrue(PW_MessagingHiddenLinks.hides('confirmLink'), 'Reminder confirm links are hidden');
            Assert.isTrue(PW_MessagingHiddenLinks.hides('formLink'), 'Reference form links are hidden');
            Assert.isTrue(PW_MessagingHiddenLinks.hides('inviteLink'), 'Shift invite links are hidden');
            Assert.isFalse(PW_MessagingHiddenLinks.hides('findShiftsLink'), 'A plain portal link is not');
        }
    }

    @IsTest
    static void onlyTheUrgentPathSendsUrgentMail() {
        System.runAs(runner()) {
            Contact ava = people(1)[0];
            PW_TemplatedSendDto changed = mail(
                ava.Id,
                'PW_Address_Changed',
                new Map<String, String>{ 'newEmail' => 'ava.new@example.org' }
            );
            PW_TemplatedSendDto confirmation = mail(
                ava.Id,
                'PW_Shift_Confirmation',
                new Map<String, String>{ 'shiftName' => 'Saturday Sort' }
            );
            PW_MessagingSendsService.capacityOverride = 5000;
            Test.startTest();
            List<PW_RecordResultDto> asked = new PW_MessagingSendsService()
                .sendTemplated(new List<PW_TemplatedSendDto>{ changed, signInFor(ava.Id, 1) });
            Integer writtenByOthers = [SELECT COUNT() FROM PW_Message__c WITH SYSTEM_MODE];
            List<PW_RecordResultDto> wrongWay = PW_MessagingSendsService.sendUrgent(
                new List<PW_TemplatedSendDto>{ confirmation }
            );
            Test.stopTest();

            for (PW_RecordResultDto result : asked) {
                Assert.isFalse(result.success, 'Another service cannot send urgent mail');
                Assert.areEqual(PW_Exception.LABEL_VALIDATION, result.errorKey, 'Its row fails as invalid');
                Assert.isNull(result.recordId, 'Nothing is saved for it');
            }
            Assert.areEqual(0, writtenByOthers, 'No Message is written for a refused urgent send');
            Assert.isFalse(wrongWay[0].success, 'The urgent path takes only urgent templates');
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, wrongWay[0].errorKey, 'Also refused as invalid');
            Assert.areEqual(0, [SELECT COUNT() FROM PW_Message__c WITH SYSTEM_MODE], 'Still no Message');
        }
    }

    // Stands in for the Sends service, as another module's test would set it.
    private class Recorder implements PW_IMessagingSendsService {
        final List<PW_TemplatedSendDto> received = new List<PW_TemplatedSendDto>();

        /**
         * Records the sends.
         * @param sends the sends
         * @return one empty result
         */
        public List<PW_RecordResultDto> sendTemplated(List<PW_TemplatedSendDto> sends) {
            received.addAll(sends);
            return new List<PW_RecordResultDto>{ new PW_RecordResultDto() };
        }

        /**
         * Sends nothing.
         * @param asOf ignored
         * @return zero
         */
        public Integer releaseHeldSends(Datetime asOf) {
            return 0;
        }
    }

    @IsTest
    static void aTestDoubleGetsUrgentMailToo() {
        Recorder recorder = new Recorder();
        PW_ServiceRegistry.setOverride('PW_MessagingSendsService', recorder);
        PW_TemplatedSendDto changed = new PW_TemplatedSendDto();
        changed.emailAddress = 'ava@example.org';
        changed.templateKey = 'PW_Address_Changed';
        System.runAs(runner()) {
            PW_MessagingSendsService.sendUrgent(new List<PW_TemplatedSendDto>{ changed });
        }
        Assert.areEqual(1, recorder.received.size(), 'The double records the urgent send');
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Message__c WITH SYSTEM_MODE], 'Messaging itself logged nothing');
    }

    @IsTest
    static void mailToAPlainAddressUsesTheLanguageGiven() {
        PW_TemplatedSendDto spanish = new PW_TemplatedSendDto();
        spanish.emailAddress = 'nueva@example.org';
        spanish.language = 'es';
        spanish.templateKey = 'PW_Address_Change_Verify';
        spanish.mergeValues = new Map<String, String>{
            'verifyLink' => 'https://x.example.org/#k=TOPHIDDEN',
            'minutes' => '30'
        };
        PW_TemplatedSendDto french = spanish.clone();
        french.language = 'fr';
        System.runAs(runner()) {
            PW_MessagingSendsComposer composer = new PW_MessagingSendsComposer(
                new List<PW_TemplatedSendDto>{ spanish, french },
                Datetime.now()
            );
            PW_MessagingSendsComposer.Composed mail = composer.compose(spanish);
            Assert.areEqual(
                System.Label.get('', 'PW_Email_Address_Change_Verify_Subject', 'es'),
                mail.message.PW_Subject__c,
                'Written in the language the sender names'
            );
            Assert.isTrue(
                mail.message.PW_Body__c.contains(System.Label.get('', 'PW_Email_Hidden_Value', 'es')),
                'The hidden link is named in that language too'
            );
            try {
                composer.compose(french);
                Assert.fail('Only English and Spanish');
            } catch (PW_Exception error) {
                Assert.areEqual(PW_Exception.LABEL_VALIDATION, error.getLabelKey(), 'Refused');
            }
        }
    }

    @IsTest
    static void aStaffReplyStoresOnlyTheWordsAndGoesAtOnce() {
        System.runAs(runner()) {
            PW_MessagingSendsService.nowOverride = Datetime.now();
            Integer hour = hourNow();
            Contact ava = PW_TestDataFactory.createContacts(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        Contact.Email => 'ava@example.org',
                        Contact.HasOptedOutOfEmail => true,
                        Contact.PW_Quiet_Start_Hour__c => hour,
                        Contact.PW_Quiet_End_Hour__c => Math.mod(hour + 1, 24)
                    }
                }
            )[0];
            PW_TemplatedSendDto reply = mail(
                ava.Id,
                'PW_Staff_Reply',
                new Map<String, String>{ 'message' => 'Yes, if he is 12 or older.', 'link' => 'https://x.example.org' }
            );
            reply.threadRef = 'T-1';
            PW_MessagingSendsComposer.Composed composed = new PW_MessagingSendsComposer(
                    new List<PW_TemplatedSendDto>{ reply },
                    PW_MessagingSendsService.nowOverride
                )
                .compose(reply);
            Assert.isTrue(composed.sendNow, 'A reply reaches someone who opted out, and is not held for quiet hours');
            Assert.areEqual('Yes, if he is 12 or older.', composed.message.PW_Body__c, 'Only the words are stored');
            Assert.areEqual('T-1', composed.message.PW_Thread_Ref__c, 'The reply joins its thread');
            Assert.areEqual(UserInfo.getUserId(), composed.message.PW_Sent_By__c, 'The staff user sent it');
            Assert.isTrue(composed.hiddenBody.contains('Yes, if he is 12 or older.'), 'The email has the words');
            Assert.isTrue(composed.hiddenBody.contains('https://x.example.org'), 'and the link to the conversation');
            Assert.isNull(PW_MessagingHiddenLinks.storedBody('PW_Shift_Confirmation', null), 'Others store the email');
        }
    }
}
