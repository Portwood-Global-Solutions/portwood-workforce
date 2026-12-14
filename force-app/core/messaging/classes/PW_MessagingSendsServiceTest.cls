/**
 * Tests for the templated sends in PW_MessagingSendsService (MSG-001).
 */
@IsTest(testFor='ApexClass:PW_MessagingSendsService')
private class PW_MessagingSendsServiceTest {
    private static final String CONFIRMATION = 'PW_Shift_Confirmation';

    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private static PW_MessagingSendsService service() {
        return new PW_MessagingSendsService();
    }

    // Quiet hours that never apply (start equals end), so sends go out at once.
    private static Map<SObjectField, Object> person(String email, String language) {
        return new Map<SObjectField, Object>{
            Contact.Email => email,
            Contact.PW_Preferred_Language__c => language,
            Contact.PW_Quiet_Start_Hour__c => 0,
            Contact.PW_Quiet_End_Hour__c => 0
        };
    }

    private static PW_TemplatedSendDto toContact(Id contactId, String templateKey) {
        PW_TemplatedSendDto send = new PW_TemplatedSendDto();
        send.contactId = contactId;
        send.templateKey = templateKey;
        send.relatedRecordId = contactId;
        send.mergeValues = new Map<String, String>{ 'shiftName' => 'Saturday Sort' };
        return send;
    }

    private static PW_TemplatedSendDto toAddress(String address) {
        PW_TemplatedSendDto send = new PW_TemplatedSendDto();
        send.emailAddress = address;
        send.templateKey = CONFIRMATION;
        send.mergeValues = new Map<String, String>{ 'shiftName' => 'Saturday Sort' };
        return send;
    }

    // Tests use the org's real email allowance and deliverability; a busy or locked-down org
    // keeps the Messages Queued instead.
    private static Boolean orgHasAllowance() {
        try {
            Messaging.reserveSingleEmailCapacity(1);
            Messaging.SingleEmailMessage probe = new Messaging.SingleEmailMessage();
            probe.setToAddresses(new List<String>{ 'probe@example.org' });
            probe.setSubject('probe');
            probe.setPlainTextBody('probe');
            return Messaging.sendEmail(new List<Messaging.SingleEmailMessage>{ probe }, false)[0].isSuccess();
        } catch (System.HandledException error) {
            return false;
        } catch (System.EmailException error) {
            return false;
        }
    }

    private static PW_Message__c messageFor(Id messageId) {
        return [
            SELECT
                PW_Status__c,
                PW_Subject__c,
                PW_Body__c,
                PW_Template_Name__c,
                PW_Related_Record_Id__c,
                PW_Email_Address__c,
                PW_Contact__c,
                PW_Sent_At__c,
                PW_Error_Detail__c
            FROM PW_Message__c
            WHERE Id = :messageId
            WITH SYSTEM_MODE
        ];
    }

    private static Integer messageCount() {
        return [SELECT COUNT() FROM PW_Message__c WHERE PW_Direction__c = 'Outbound' WITH SYSTEM_MODE];
    }

    private static Integer currentHour() {
        PW_Settings__mdt config = PW_Settings__mdt.getInstance('Default');
        String zone = String.isBlank(config?.PW_Default_Time_Zone__c)
            ? UserInfo.getTimeZone().getID()
            : config.PW_Default_Time_Zone__c;
        return Integer.valueOf(PW_MessagingSendsService.nowOverride.format('H', zone));
    }

    @IsTest
    static void aConfirmationIsLoggedAndHandedToSalesforce() {
        System.runAs(runner()) {
            Contact ava = PW_TestDataFactory.createContacts(
                new List<Map<SObjectField, Object>>{ person('ava@example.org', 'en_US') }
            )[0];
            Boolean allowance = orgHasAllowance();
            Test.startTest();
            List<PW_RecordResultDto> results = service()
                .sendTemplated(new List<PW_TemplatedSendDto>{ toContact(ava.Id, CONFIRMATION) });
            Assert.areEqual(
                'Queued',
                messageFor(results[0].recordId).PW_Status__c,
                'The Message is Queued until the job runs'
            );
            Test.stopTest();
            Assert.isTrue(results[0].success, 'The send succeeds');
            Assert.isNull(results[0].errorKey, 'A good send has no error');
            PW_Message__c logged = messageFor(results[0].recordId);
            Assert.areEqual(CONFIRMATION, logged.PW_Template_Name__c, 'The template is logged');
            Assert.areEqual(String.valueOf(ava.Id), logged.PW_Related_Record_Id__c, 'The related record is logged');
            Assert.areEqual(ava.Id, logged.PW_Contact__c, 'The Message is logged with the Contact');
            Assert.areEqual('ava@example.org', logged.PW_Email_Address__c, 'The address is logged');
            Assert.isTrue(logged.PW_Subject__c.contains('Saturday Sort'), 'The merge value fills the subject');
            Assert.isFalse(logged.PW_Body__c.contains('{'), 'Unfilled placeholders are removed from the body');
            if (allowance) {
                Assert.areNotEqual('Queued', logged.PW_Status__c, 'The job hands the email to Salesforce');
            }
        }
    }

    @IsTest
    static void aSpanishSpeakerGetsTheSpanishTemplate() {
        System.runAs(runner()) {
            Contact eva = PW_TestDataFactory.createContacts(
                new List<Map<SObjectField, Object>>{ person('eva@example.org', 'es') }
            )[0];
            String spanish = System.Label.get('', 'PW_Email_Shift_Confirmation_Subject', 'es')
                .replace('{shiftName}', 'Saturday Sort');
            Test.startTest();
            List<PW_RecordResultDto> results = service()
                .sendTemplated(new List<PW_TemplatedSendDto>{ toContact(eva.Id, CONFIRMATION) });
            Test.stopTest();
            Assert.areEqual(spanish, messageFor(results[0].recordId).PW_Subject__c, 'The subject is in Spanish');
        }
    }

    @IsTest
    static void peopleWhoCannotGetEmailFailTheirRowOnly() {
        System.runAs(runner()) {
            List<Contact> people = PW_TestDataFactory.createContacts(
                new List<Map<SObjectField, Object>>{
                    person('ava@example.org', 'en_US'),
                    new Map<SObjectField, Object>{ Contact.Email => null },
                    new Map<SObjectField, Object>{ Contact.HasOptedOutOfEmail => true }
                }
            );
            Test.startTest();
            List<PW_RecordResultDto> results = service()
                .sendTemplated(
                    new List<PW_TemplatedSendDto>{
                        toContact(people[0].Id, CONFIRMATION),
                        toContact(people[1].Id, CONFIRMATION),
                        toContact(people[2].Id, CONFIRMATION)
                    }
                );
            Test.stopTest();
            Assert.isTrue(results[0].success, 'Ava gets her email');
            Assert.areEqual(
                PW_MessagingSendsComposer.LABEL_NO_RECIPIENT,
                results[1].errorKey,
                'No address fails the row'
            );
            Assert.areEqual(
                PW_MessagingSendsComposer.LABEL_NO_RECIPIENT,
                results[2].errorKey,
                'Opted out fails the row'
            );
            Assert.isFalse(results[2].success, 'Opted out is not a success');
            Assert.areEqual(1, messageCount(), 'Only the good send is logged');
        }
    }

    @IsTest
    static void eachSendNamesExactlyOneKnownRecipientAndTemplate() {
        System.runAs(runner()) {
            Contact ava = PW_TestDataFactory.createContacts(
                new List<Map<SObjectField, Object>>{ person('ava@example.org', 'en_US') }
            )[0];
            PW_TemplatedSendDto none = toAddress(null);
            PW_TemplatedSendDto two = toContact(ava.Id, CONFIRMATION);
            two.emailAddress = 'two@example.org';
            PW_TemplatedSendDto badAddress = toAddress('not an address');
            PW_TemplatedSendDto unknownTemplate = toAddress('friend@example.org');
            unknownTemplate.templateKey = 'PW_No_Such_Template';
            PW_TemplatedSendDto wrongIdType = toContact(UserInfo.getUserId(), CONFIRMATION);
            PW_TemplatedSendDto staff = toAddress(null);
            staff.userId = UserInfo.getUserId();
            Test.startTest();
            List<PW_RecordResultDto> results = service()
                .sendTemplated(
                    new List<PW_TemplatedSendDto>{
                        none,
                        two,
                        badAddress,
                        unknownTemplate,
                        wrongIdType,
                        null,
                        toAddress('friend@example.org'),
                        staff
                    }
                );
            Test.stopTest();
            for (Integer i = 0; i < 6; i++) {
                Assert.areEqual(PW_Exception.LABEL_VALIDATION, results[i].errorKey, 'Row ' + i + ' fails validation');
            }
            Assert.isTrue(results[6].success, 'A plain address works');
            Assert.isTrue(results[7].success, 'A staff User works');
            Assert.areEqual(
                UserInfo.getUserId(),
                [SELECT PW_User__c FROM PW_Message__c WHERE Id = :results[7].recordId WITH SYSTEM_MODE].PW_User__c,
                'The staff User is logged'
            );
        }
    }

    @IsTest
    static void moreThan200SendsAreRefused() {
        System.runAs(runner()) {
            List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
            for (Integer i = 0; i <= PW_MessagingSendsService.MAX_SENDS; i++) {
                sends.add(toAddress('person' + i + '@example.org'));
            }
            try {
                service().sendTemplated(sends);
                Assert.fail('201 sends should be refused');
            } catch (PW_Exception refused) {
                Assert.areEqual(PW_MessagingSendsService.LABEL_TOO_MANY, refused.getLabelKey(), 'Too many is refused');
            }
            Assert.areEqual(0, messageCount(), 'No Message is logged');
            Assert.areEqual(0, service().sendTemplated(null).size(), 'No sends, no results');
        }
    }

    @IsTest
    static void quietHoursHoldTheEmailUntilTheReleaseAfterThem() {
        System.runAs(runner()) {
            PW_MessagingSendsService.nowOverride = Datetime.now();
            Integer hour = currentHour();
            Contact ava = PW_TestDataFactory.createContacts(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        Contact.Email => 'ava@example.org',
                        Contact.PW_Quiet_Start_Hour__c => hour,
                        Contact.PW_Quiet_End_Hour__c => Math.mod(hour + 1, 24)
                    }
                }
            )[0];
            PW_TemplatedSendDto signIn = toContact(ava.Id, 'PW_Login_Link');
            Test.startTest();
            List<PW_RecordResultDto> results = service()
                .sendTemplated(new List<PW_TemplatedSendDto>{ toContact(ava.Id, CONFIRMATION) });
            results.addAll(PW_MessagingSendsService.sendUrgent(new List<PW_TemplatedSendDto>{ signIn }));
            Test.stopTest();
            Boolean allowance = orgHasAllowance();
            Assert.isTrue(results[0].success, 'A held send still succeeds');
            Assert.areEqual(
                'Queued',
                messageFor(results[0].recordId).PW_Status__c,
                'The confirmation waits for quiet hours to end'
            );
            if (allowance) {
                Assert.areNotEqual(
                    'Queued',
                    messageFor(results[1].recordId).PW_Status__c,
                    'The sign-in link goes at once'
                );
            }
            Test.setCreatedDate(results[0].recordId, PW_MessagingSendsService.nowOverride.addHours(-1));
            Assert.areEqual(
                0,
                service().releaseHeldSends(PW_MessagingSendsService.nowOverride),
                'Nothing goes out during quiet hours'
            );
            Integer released = service().releaseHeldSends(PW_MessagingSendsService.nowOverride.addHours(2));
            Assert.areEqual(allowance ? 1 : 0, released, 'The release after quiet hours sends it');
        }
    }

    @IsTest
    static void pastTheDailyLimitTheMessageStaysQueued() {
        System.runAs(runner()) {
            Contact ava = PW_TestDataFactory.createContacts(
                new List<Map<SObjectField, Object>>{ person('ava@example.org', 'en_US') }
            )[0];
            PW_MessagingSendsService.capacityOverride = 0;
            Test.startTest();
            List<PW_RecordResultDto> results = service()
                .sendTemplated(new List<PW_TemplatedSendDto>{ toContact(ava.Id, CONFIRMATION) });
            Test.stopTest();
            Assert.isFalse(results[0].success, 'The row fails');
            Assert.areEqual(
                PW_MessagingSendsService.LABEL_DAILY_LIMIT,
                results[0].errorKey,
                'The row names the daily limit'
            );
            PW_Message__c logged = messageFor(results[0].recordId);
            Assert.areEqual('Queued', logged.PW_Status__c, 'The Message stays Queued for a later release');
            Assert.isNotNull(logged.PW_Error_Detail__c, 'The wait is explained');
        }
    }

    @IsTest
    static void newsAndRemindersFollowThePersonsChoices() {
        System.runAs(runner()) {
            List<Contact> people = PW_TestDataFactory.createContacts(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        Contact.PW_Email_Opt_In__c => false,
                        Contact.PW_Reminders_Enabled__c => false
                    },
                    new Map<SObjectField, Object>{
                        Contact.PW_Email_Opt_In__c => true,
                        Contact.PW_Preferred_Channel__c => 'Email',
                        Contact.PW_Reminders_Enabled__c => true,
                        Contact.PW_Quiet_Start_Hour__c => 0,
                        Contact.PW_Quiet_End_Hour__c => 0
                    }
                }
            );
            Test.startTest();
            List<PW_RecordResultDto> results = service()
                .sendTemplated(
                    new List<PW_TemplatedSendDto>{
                        toContact(people[0].Id, 'PW_We_Miss_You'),
                        toContact(people[0].Id, 'PW_Shift_Reminder'),
                        toContact(people[1].Id, 'PW_We_Miss_You'),
                        toContact(people[1].Id, 'PW_Shift_Reminder')
                    }
                );
            Test.stopTest();
            Assert.areEqual(
                PW_MessagingSendsComposer.LABEL_NO_RECIPIENT,
                results[0].errorKey,
                'No news without the opt-in'
            );
            Assert.areEqual(
                PW_MessagingSendsComposer.LABEL_NO_RECIPIENT,
                results[1].errorKey,
                'No reminder when reminders are off'
            );
            Assert.isTrue(results[2].success, 'News goes to people who opted in');
            Assert.isTrue(results[3].success, 'Reminders go to people who want them');
        }
    }

    @IsTest
    static void twoHundredSendsStayWithinTheBudget() {
        System.runAs(runner()) {
            List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
            for (Integer i = 0; i < PW_MessagingSendsService.MAX_SENDS; i++) {
                rows.add(person('bulk' + i + '@example.org', Math.mod(i, 2) == 0 ? 'en_US' : 'es'));
            }
            List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
            for (Contact volunteer : PW_TestDataFactory.createContacts(rows)) {
                sends.add(toContact(volunteer.Id, CONFIRMATION));
            }
            PW_MessagingSendsService.capacityOverride = 5000;
            Test.startTest();
            Integer queriesBefore = Limits.getQueries();
            Integer dmlBefore = Limits.getDmlStatements();
            Integer cpuBefore = Limits.getCpuTime();
            List<PW_RecordResultDto> results = service().sendTemplated(sends);
            Assert.isTrue(Limits.getQueries() - queriesBefore <= 4, 'At most 4 SOQL queries');
            Assert.isTrue(Limits.getDmlStatements() - dmlBefore <= 1, 'At most 1 DML statement');
            Assert.isTrue(Limits.getCpuTime() - cpuBefore <= 5000, 'At most 5000 ms of CPU');
            Test.stopTest();
            Assert.areEqual(200, results.size(), 'One result per send');
            for (PW_RecordResultDto result : results) {
                Assert.isTrue(result.success, 'Every send succeeds');
            }
        }
    }

    @IsTest
    static void nothingHeldMeansNothingReleased() {
        System.runAs(runner()) {
            Assert.areEqual(0, service().releaseHeldSends(null), 'Nothing to release');
            Assert.areEqual(0, PW_HeldSendJob.deliver(new List<PW_Message__c>()), 'Nothing to deliver');
            Assert.isNotNull(PW_MessagingSendsService.remainingDailyEmails(), 'The org reports its email allowance');
        }
    }

    @IsTest
    static void dueBulkSendsAreReleasedAndHeldOnesWait() {
        System.runAs(runner()) {
            Contact ava = PW_TestDataFactory.createContacts(
                new List<Map<SObjectField, Object>>{ person('ava@example.org', 'en_US') }
            )[0];
            List<PW_Broadcast__c> bulkSends = PW_TestDataFactoryEngagement.broadcast()
                .insertRows(
                    new List<Map<SObjectField, Object>>{
                        new Map<SObjectField, Object>{
                            PW_Broadcast__c.PW_Status__c => 'Scheduled',
                            PW_Broadcast__c.PW_Send_At__c => Datetime.now().addMinutes(-1)
                        },
                        new Map<SObjectField, Object>{
                            PW_Broadcast__c.PW_Status__c => 'Scheduled',
                            PW_Broadcast__c.PW_Send_At__c => Datetime.now().addMinutes(4)
                        }
                    }
                );
            List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
            for (Integer i = 0; i < 3; i++) {
                rows.add(
                    new Map<SObjectField, Object>{
                        PW_Message__c.PW_Contact__c => ava.Id,
                        PW_Message__c.PW_Broadcast__c => bulkSends[i == 2 ? 1 : 0].Id,
                        PW_Message__c.PW_Email_Address__c => 'ava@example.org',
                        PW_Message__c.PW_Subject__c => 'Parking has moved',
                        PW_Message__c.PW_Body__c => 'Park behind the hall.'
                    }
                );
            }
            PW_TestDataFactoryEngagement.message().insertRows(rows);
            Boolean allowance = orgHasAllowance();
            Test.startTest();
            Integer released = service().releaseHeldSends(Datetime.now());
            Test.stopTest();
            Assert.areEqual(allowance ? 2 : 0, released, 'The due Bulk Send goes out');
            Map<Id, PW_Broadcast__c> after = new Map<Id, PW_Broadcast__c>(
                [SELECT PW_Status__c FROM PW_Broadcast__c WHERE Id IN :bulkSends WITH SYSTEM_MODE]
            );
            Assert.areEqual(
                allowance ? 'Sent' : 'Scheduled',
                after.get(bulkSends[0].Id).PW_Status__c,
                'The due Bulk Send is Sent'
            );
            Assert.areEqual('Scheduled', after.get(bulkSends[1].Id).PW_Status__c, 'The held Bulk Send still waits');
        }
    }

    @IsTest
    static void aBulkSendMessageWaitsForItsSendAt() {
        System.runAs(runner()) {
            // A bulk message to a roster is operational: no news opt-in, but Portal Only is honored.
            Map<SObjectField, Object> portalOnly = person('ben@example.org', 'en_US');
            portalOnly.put(Contact.PW_Preferred_Channel__c, 'Portal Only');
            List<Contact> people = PW_TestDataFactory.createContacts(
                new List<Map<SObjectField, Object>>{ person('ava@example.org', 'en_US'), portalOnly }
            );
            Contact ava = people[0];
            PW_Broadcast__c bulkSend = PW_TestDataFactoryEngagement.broadcast()
                .insertRows(
                    new List<Map<SObjectField, Object>>{
                        new Map<SObjectField, Object>{
                            PW_Broadcast__c.PW_Status__c => 'Scheduled',
                            PW_Broadcast__c.PW_Send_At__c => Datetime.now().addMinutes(5)
                        }
                    }
                )[0];
            PW_TemplatedSendDto send = new PW_TemplatedSendDto();
            send.contactId = ava.Id;
            send.templateKey = 'PW_Bulk_Message';
            send.relatedRecordId = bulkSend.Id;
            send.mergeValues = new Map<String, String>{ 'subject' => 'Parking', 'message' => 'Park behind.' };
            PW_TemplatedSendDto toBen = (PW_TemplatedSendDto) JSON.deserialize(
                JSON.serialize(send),
                PW_TemplatedSendDto.class
            );
            toBen.contactId = people[1].Id;
            Test.startTest();
            List<PW_RecordResultDto> results = service().sendTemplated(new List<PW_TemplatedSendDto>{ send, toBen });
            Integer queuedJobs = Limits.getQueueableJobs();
            Test.stopTest();
            Assert.areEqual(0, queuedJobs, 'Nothing goes out before Send At');
            PW_Message__c saved = [
                SELECT PW_Broadcast__c, PW_Status__c
                FROM PW_Message__c
                WHERE Id = :results[0].recordId
                WITH SYSTEM_MODE
            ];
            Assert.areEqual(bulkSend.Id, saved.PW_Broadcast__c, 'Tied to its Bulk Send');
            Assert.areEqual('Queued', saved.PW_Status__c, 'Held until Send At');
            Assert.areEqual(
                PW_MessagingSendsComposer.LABEL_NO_RECIPIENT,
                results[1].errorKey,
                'Portal Only people get no bulk email'
            );
        }
    }
}
