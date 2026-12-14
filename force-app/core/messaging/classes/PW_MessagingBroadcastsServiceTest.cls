/**
 * Tests for the Broadcasts part of Messaging: audiences, held bulk sends, and stopping them
 * (MSG-007). Reminders are tested in PW_ReminderJobTest.
 */
@IsTest(testFor='ApexClass:PW_MessagingBroadcastsService')
private class PW_MessagingBroadcastsServiceTest {
    private static PW_MessagingBroadcastsService service() {
        return new PW_MessagingBroadcastsService();
    }

    private static User coordinator() {
        return PW_TestDataFactory.createUser('Standard User', new List<String>{ 'PW_Coordinator' });
    }

    // Contacts without an Account are private, so each person belongs to the staff user who asks.
    private static Map<SObjectField, Object> person(String firstName, String email, Id ownerId) {
        return new Map<SObjectField, Object>{
            Contact.FirstName => firstName,
            Contact.LastName => 'Reed',
            Contact.Email => email,
            Contact.OwnerId => ownerId,
            Contact.PW_Volunteer_Status__c => 'Active',
            Contact.PW_Quiet_Start_Hour__c => 0,
            Contact.PW_Quiet_End_Hour__c => 0
        };
    }

    private static PW_Shift__c shiftWith(List<Contact> people) {
        PW_Shift__c shift = PW_TestDataFactoryScheduling.shift()
            .withStart(Datetime.now().addDays(3))
            .withEnd(Datetime.now().addDays(3).addHours(3))
            .insertOne();
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Contact booked : people) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Assignment__c.PW_Shift__c => shift.Id,
                    PW_Assignment__c.PW_Contact__c => booked.Id,
                    PW_Assignment__c.PW_Status__c => 'Confirmed'
                }
            );
        }
        PW_TestDataFactoryScheduling.assignment().insertRows(rows);
        return shift;
    }

    private static List<Contact> rosterFor(Id ownerId) {
        Map<SObjectField, Object> optedOut = person('Cy', 'cy@example.org', ownerId);
        optedOut.put(Contact.HasOptedOutOfEmail, true);
        Map<SObjectField, Object> portalOnly = person('Dee', 'dee@example.org', ownerId);
        portalOnly.put(Contact.PW_Preferred_Channel__c, 'Portal Only');
        return PW_TestDataFactory.createContacts(
            new List<Map<SObjectField, Object>>{
                person('Ava', 'ava@example.org', ownerId),
                person('Ben', 'ben@example.org', ownerId),
                optedOut,
                portalOnly,
                person('Ned', null, ownerId)
            }
        );
    }

    private static PW_AudienceQueryDto audience(String kind, Id recordId) {
        PW_AudienceQueryDto query = new PW_AudienceQueryDto();
        query.kind = kind;
        query.recordId = recordId;
        query.contactIds = new List<Id>();
        return query;
    }

    private static PW_MessageDraftDto draft(PW_AudienceQueryDto query, String subject, String body) {
        PW_MessageDraftDto answers = new PW_MessageDraftDto();
        answers.audience = query;
        answers.subject = subject;
        answers.bodyHtml = body;
        return answers;
    }

    private static String refusal(PW_MessageDraftDto answers) {
        try {
            service().sendMessage(answers);
            return 'none';
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
    }

    private static Integer bulkSendCount() {
        return [SELECT COUNT() FROM PW_Broadcast__c WHERE CreatedDate = TODAY WITH SYSTEM_MODE];
    }

    @IsTest
    static void previewCountsWhoIsReachedAndWhoIsSkipped() {
        User casey = coordinator();
        PW_Shift__c shift = shiftWith(rosterFor(casey.Id));
        System.runAs(casey) {
            Test.startTest();
            PW_AudiencePreviewDto counts = service().previewAudience(audience('Shift', shift.Id));
            Integer queries = Limits.getQueries();
            Test.stopTest();
            Assert.areEqual(2, counts.count, 'Ava and Ben can get it');
            Assert.areEqual(2, counts.optedOut, 'Cy opted out and Dee uses the portal only');
            Assert.areEqual(1, counts.noEmail, 'Ned has no email');
            Assert.areEqual(new List<String>{ 'Ava Reed', 'Ben Reed' }, counts.sampleNames, 'Names to check');
            Assert.isTrue(queries <= 4, 'Within 4 queries, used ' + queries);
            Assert.areEqual(0, [SELECT COUNT() FROM PW_Message__c WITH SYSTEM_MODE], 'No Message logged');
        }
    }

    @IsTest
    static void previewRefusesAnAudienceThatIsNotComplete() {
        PW_AudienceQueryDto noDays = audience('NoShiftInDays', null);
        noDays.days = 0;
        PW_AudienceQueryDto wrongPerson = audience('Contacts', null);
        wrongPerson.contactIds = new List<Id>{ UserInfo.getUserId() };
        PW_AudienceQueryDto tag = audience('Tag', null);
        tag.tagName = 'Drivers';
        List<PW_AudienceQueryDto> cases = new List<PW_AudienceQueryDto>{
            null,
            audience('Shift', null),
            audience('Shift', UserInfo.getUserId()),
            audience('Planet', null),
            audience('Contacts', null),
            noDays,
            wrongPerson,
            tag
        };
        System.runAs(new User(Id = UserInfo.getUserId())) {
            for (Integer i = 0; i < cases.size(); i++) {
                try {
                    service().previewAudience(cases[i]);
                    Assert.fail('Case ' + i + ' should be refused');
                } catch (PW_Exception error) {
                    Assert.areEqual(PW_Exception.LABEL_VALIDATION, error.getLabelKey(), 'Case ' + i);
                }
            }
        }
    }

    @IsTest
    static void previewRunsInUserMode() {
        User outsider = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        PW_Shift__c shift = shiftWith(rosterFor(UserInfo.getUserId()));
        System.runAs(outsider) {
            Integer reached = 0;
            try {
                reached = service().previewAudience(audience('Shift', shift.Id)).count;
            } catch (QueryException refused) {
                Assert.isNotNull(refused.getMessage(), 'User mode refuses the query');
            }
            Assert.areEqual(0, reached, 'A user without access reaches nobody');
        }
    }

    @IsTest
    static void aBulkMessageIsHeldSoItCanBeStopped() {
        User casey = coordinator();
        PW_Shift__c shift = shiftWith(rosterFor(casey.Id));
        System.runAs(casey) {
            PW_MessagingBroadcastsService.nowOverride = Datetime.now();
            Test.startTest();
            PW_SendResultDto sent = service()
                .sendMessage(
                    draft(audience('Shift', shift.Id), 'Parking has moved', '<p>Please park behind the warehouse.</p>')
                );
            Integer queuedJobs = Limits.getQueueableJobs();
            Test.stopTest();

            Assert.areEqual(2, sent.queued, 'Ava and Ben');
            Assert.areEqual(2, sent.skippedOptOut, 'Cy and Dee');
            Assert.areEqual(
                PW_MessagingBroadcastsService.nowOverride.addMinutes(5),
                sent.stopUntil,
                'Held five minutes'
            );
            Assert.areEqual(0, queuedJobs, 'Nothing is handed to Salesforce yet');
            PW_Broadcast__c bulkSend = [
                SELECT PW_Subject__c, PW_Status__c, PW_Kind__c, PW_Send_At__c, PW_Recipient_Count__c, PW_Shift__c
                FROM PW_Broadcast__c
                WHERE Id = :sent.batchId
                WITH SYSTEM_MODE
            ];
            Assert.areEqual('Parking has moved', bulkSend.PW_Subject__c, 'Subject');
            Assert.areEqual('Scheduled', bulkSend.PW_Status__c, 'Held');
            Assert.areEqual('Operational', bulkSend.PW_Kind__c, 'A roster gets an operational send');
            Assert.areEqual(sent.stopUntil, bulkSend.PW_Send_At__c, 'Send At');
            Assert.areEqual(2, bulkSend.PW_Recipient_Count__c, 'Recipients');
            Assert.areEqual(shift.Id, bulkSend.PW_Shift__c, 'Tied to the shift');
            List<PW_Message__c> held = [
                SELECT PW_Status__c, PW_Body__c
                FROM PW_Message__c
                WHERE PW_Broadcast__c = :sent.batchId
                WITH SYSTEM_MODE
            ];
            Assert.areEqual(2, held.size(), 'One Message each');
            Assert.areEqual('Queued', held[0].PW_Status__c, 'Held');
            Assert.isTrue(held[0].PW_Body__c.contains('Please park behind the warehouse.'), 'Plain words, no tags');
        }
    }

    @IsTest
    static void aNewsSendGoesOnlyToPeopleWhoOptedIn() {
        User casey = coordinator();
        // The same three choices twice: three people with no shift, and three on a shift.
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (String cohort : new List<String>{ 'Lapsed', 'Booked' }) {
            Map<SObjectField, Object> ava = person('Ava' + cohort, 'ava' + cohort + '@example.org', casey.Id);
            ava.put(Contact.PW_Email_Opt_In__c, true);
            Map<SObjectField, Object> dee = person('Dee' + cohort, 'dee' + cohort + '@example.org', casey.Id);
            dee.put(Contact.PW_Email_Opt_In__c, true);
            dee.put(Contact.PW_Preferred_Channel__c, 'Portal Only');
            rows.addAll(
                new List<Map<SObjectField, Object>>{
                    ava,
                    person('Ben' + cohort, 'ben' + cohort + '@example.org', casey.Id),
                    dee
                }
            );
        }
        List<Contact> people = PW_TestDataFactory.createContacts(rows);
        PW_Shift__c shift = shiftWith(new List<Contact>{ people[3], people[4], people[5] });
        PW_AudienceQueryDto quiet = audience('NoShiftInDays', null);
        quiet.days = 90;
        System.runAs(casey) {
            PW_SendResultDto lapsed = service().sendMessage(draft(quiet, 'We miss you', '<p>Come back soon.</p>'));
            PW_MessageDraftDto newsToShift = draft(audience('Shift', shift.Id), 'Gala', '<p>Join us.</p>');
            newsToShift.kind = 'News';
            PW_SendResultDto roster = service().sendMessage(newsToShift);

            Assert.areEqual(1, lapsed.queued, 'Only Ava opted in and gets email');
            Assert.areEqual(2, lapsed.skippedOptOut, 'Ben did not opt in; Dee uses the portal only');
            Assert.areEqual(
                'News',
                [SELECT PW_Kind__c FROM PW_Broadcast__c WHERE Id = :lapsed.batchId WITH SYSTEM_MODE].PW_Kind__c,
                'A blank kind beyond a roster is news'
            );
            Assert.areEqual(1, roster.queued, 'A news send to a roster also needs the opt-in');
        }
    }

    @IsTest
    static void aBulkMessageIsRefusedWhenItCannotGoOut() {
        User casey = coordinator();
        List<Contact> people = rosterFor(casey.Id);
        PW_Shift__c shift = shiftWith(people);
        PW_Shift__c unreachable = shiftWith(new List<Contact>{ people[2], people[4] });
        PW_AudienceQueryDto named = audience('Contacts', null);
        named.contactIds = new List<Id>{ people[0].Id };
        PW_MessageDraftDto operationalList = draft(named, 'Hello', '<p>Hi</p>');
        operationalList.kind = 'Operational';
        PW_MessageDraftDto oddKind = draft(audience('Shift', shift.Id), 'Hello', '<p>Hi</p>');
        oddKind.kind = 'Urgent';
        System.runAs(casey) {
            Assert.areEqual(
                PW_MessagingBroadcastsService.LABEL_EMPTY_MESSAGE,
                refusal(draft(audience('Shift', shift.Id), ' ', '<p>Hi</p>')),
                'No subject'
            );
            Assert.areEqual(
                PW_MessagingBroadcastsService.LABEL_EMPTY_MESSAGE,
                refusal(draft(audience('Shift', shift.Id), 'Hello', '<p> </p>')),
                'No words'
            );
            Assert.areEqual(PW_MessagingBroadcastsService.LABEL_EMPTY_MESSAGE, refusal(null), 'No draft');
            Assert.areEqual(
                PW_Exception.LABEL_VALIDATION,
                refusal(draft(audience('Shift', shift.Id), 'x'.repeat(256), '<p>Hi</p>')),
                'Subject too long'
            );
            Assert.areEqual(
                PW_MessagingBroadcastsService.LABEL_NO_RECIPIENTS,
                refusal(draft(audience('Shift', unreachable.Id), 'Hello', '<p>Hi</p>')),
                'Nobody on that shift can get email'
            );
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, refusal(operationalList), 'Operational needs a roster');
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, refusal(oddKind), 'Only Operational or News');
            Assert.areEqual(0, bulkSendCount(), 'No Bulk Send is saved');
        }
    }

    @IsTest
    static void aChosenSendTimeIsKept() {
        User casey = coordinator();
        PW_Shift__c shift = shiftWith(rosterFor(casey.Id));
        Datetime tomorrow = Datetime.now().addDays(1);
        PW_MessageDraftDto later = draft(audience('Shift', shift.Id), 'Tomorrow', '<p>See you</p>');
        later.sendAt = tomorrow;
        System.runAs(casey) {
            Assert.areEqual(tomorrow, service().sendMessage(later).stopUntil, 'Held until the chosen time');
        }
    }

    @IsTest
    static void stoppingAHeldSendStopsEachMessage() {
        User casey = coordinator();
        PW_Shift__c shift = shiftWith(rosterFor(casey.Id));
        System.runAs(casey) {
            PW_SendResultDto sent = service()
                .sendMessage(draft(audience('Shift', shift.Id), 'Parking has moved', '<p>Park behind.</p>'));
            Test.startTest();
            Integer stopped = service().stopSend(sent.batchId);
            Integer queries = Limits.getQueries();
            Test.stopTest();

            Assert.areEqual(2, stopped, 'Both Messages');
            Assert.isTrue(queries <= 2, 'Within 2 queries, used ' + queries);
            Assert.areEqual(
                'Stopped',
                [SELECT PW_Status__c FROM PW_Broadcast__c WHERE Id = :sent.batchId WITH SYSTEM_MODE].PW_Status__c,
                'The Bulk Send is stopped'
            );
            Assert.areEqual(
                2,
                [
                    SELECT COUNT()
                    FROM PW_Message__c
                    WHERE PW_Broadcast__c = :sent.batchId AND PW_Status__c = 'Stopped'
                    WITH SYSTEM_MODE
                ],
                'So is each Message'
            );
            Assert.areEqual(
                0,
                PW_MessagingServices.sends().releaseHeldSends(Datetime.now().addHours(1)),
                'Nothing goes out later'
            );
            Assert.areEqual(
                PW_MessagingBroadcastsService.LABEL_TOO_LATE,
                stopRefusal(sent.batchId),
                'A stopped send cannot be stopped again'
            );
        }
    }

    @IsTest
    static void stoppingIsRefusedForASendThatIsGoneOrAlreadySent() {
        User casey = coordinator();
        System.runAs(casey) {
            PW_Broadcast__c sent = PW_TestDataFactoryEngagement.broadcast()
                .insertRows(
                    new List<Map<SObjectField, Object>>{
                        new Map<SObjectField, Object>{ PW_Broadcast__c.PW_Status__c => 'Sent' }
                    }
                )[0];
            Id missing =
                PW_Broadcast__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() +
                '000000000001';
            Assert.areEqual(PW_MessagingBroadcastsService.LABEL_TOO_LATE, stopRefusal(sent.Id), 'Already sent');
            Assert.areEqual(PW_MessagingBroadcastsService.LABEL_NOT_FOUND, stopRefusal(missing), 'Gone');
            Assert.areEqual(PW_MessagingBroadcastsService.LABEL_NOT_FOUND, stopRefusal(casey.Id), 'Not a Bulk Send');
            Assert.areEqual(PW_MessagingBroadcastsService.LABEL_NOT_FOUND, stopRefusal(null), 'No Id');
        }
    }

    private static String stopRefusal(Id batchId) {
        try {
            service().stopSend(batchId);
            return 'none';
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
    }

    @IsTest
    static void onlyHeldSendsAreListed() {
        User casey = coordinator();
        System.runAs(casey) {
            Datetime sendsAt = Datetime.now().addMinutes(4);
            PW_TestDataFactoryEngagement.broadcast()
                .insertRows(
                    new List<Map<SObjectField, Object>>{
                        new Map<SObjectField, Object>{
                            PW_Broadcast__c.PW_Subject__c => 'Parking has moved',
                            PW_Broadcast__c.PW_Status__c => 'Scheduled',
                            PW_Broadcast__c.PW_Kind__c => 'Operational',
                            PW_Broadcast__c.PW_Send_At__c => sendsAt,
                            PW_Broadcast__c.PW_Recipient_Count__c => 2
                        },
                        new Map<SObjectField, Object>{
                            PW_Broadcast__c.PW_Subject__c => 'Old news',
                            PW_Broadcast__c.PW_Status__c => 'Sent'
                        },
                        new Map<SObjectField, Object>{
                            PW_Broadcast__c.PW_Subject__c => 'Never mind',
                            PW_Broadcast__c.PW_Status__c => 'Stopped'
                        }
                    }
                );
            Test.startTest();
            List<PW_PendingSendDto> pending = service().listPendingSends();
            Integer queries = Limits.getQueries();
            Test.stopTest();

            Assert.areEqual(1, pending.size(), 'Only the held send');
            Assert.areEqual('Parking has moved', pending[0].subject, 'Subject');
            Assert.areEqual(2, pending[0].recipients, 'Recipients');
            Assert.areEqual('Operational', pending[0].kind, 'Kind');
            Assert.areEqual(sendsAt, pending[0].sendsAt, 'When it goes out');
            Assert.areEqual(
                [SELECT Name FROM User WHERE Id = :casey.Id WITH SYSTEM_MODE].Name,
                pending[0].createdByName,
                'Who queued it'
            );
            Assert.areEqual(1, queries, 'One query');
        }
    }

    @IsTest
    static void twoHundredPeopleAreQueuedWithinTheBudget() {
        User casey = coordinator();
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Integer i = 0; i < 200; i++) {
            rows.add(person('Volunteer' + i, 'volunteer' + i + '@example.org', casey.Id));
        }
        PW_Shift__c shift = shiftWith(PW_TestDataFactory.createContacts(rows));
        System.runAs(casey) {
            Test.startTest();
            PW_SendResultDto sent = service()
                .sendMessage(draft(audience('Shift', shift.Id), 'Bring water', '<p>It will be hot.</p>'));
            Integer queries = Limits.getQueries();
            Integer writes = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            Test.stopTest();

            Assert.areEqual(200, sent.queued, 'Everyone');
            Assert.isTrue(queries <= 5, 'Within 5 queries, used ' + queries);
            Assert.isTrue(writes <= 2, 'Within 2 writes, used ' + writes);
            Assert.isTrue(cpu <= 4000, 'Within 4000 ms of CPU, used ' + cpu);
        }
    }
}
