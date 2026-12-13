// MSG-002 tests written apart from the code, from score/contracts/messaging.yaml and the @card:MSG-002
// staff scenarios in score/acceptance/msg.feature as they stand on m0/slice-plan (A21, A22):
// listThreads and replyToVolunteer.
@IsTest(testFor='ApexClass:PW_MessagingInboxService, ApexClass:PW_MessagingInboxSelector')
private class PW_MessagingInboxStaffSpecTest {
    private static final String VALIDATION = 'PW_Error_Validation';
    private static final String DAILY_LIMIT = 'PW_Error_Msg_Daily_Limit';
    private static final String STAFF_REPLY = 'PW_Staff_Reply';
    private static final Integer MANY = 200;

    /**
     * Stands in for Messaging.sendTemplated, records what would be sent, and can answer every row
     * with one error.
     */
    private class RecordingSends implements PW_IMessagingSendsService {
        final List<PW_TemplatedSendDto> sent = new List<PW_TemplatedSendDto>();
        String failWith;

        /**
         * Records the sends; each row fails with failWith when it is set.
         * @param sends the sends
         * @return one result per send
         */
        public List<PW_RecordResultDto> sendTemplated(List<PW_TemplatedSendDto> sends) {
            List<PW_RecordResultDto> results = new List<PW_RecordResultDto>();
            for (PW_TemplatedSendDto send : sends) {
                sent.add(send);
                PW_RecordResultDto result = new PW_RecordResultDto();
                result.success = failWith == null;
                result.errorKey = failWith;
                results.add(result);
            }
            return results;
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

    private static RecordingSends recordSends() {
        RecordingSends sends = new RecordingSends();
        PW_ServiceRegistry.setOverride('PW_MessagingSendsService', sends);
        return sends;
    }

    private static PW_IMessagingInboxService service() {
        return PW_MessagingServices.inbox();
    }

    private static User coordinator() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
    }

    // A volunteer the coordinator can see. In an org, Chapters.shareChapterRecords shares every
    // volunteer with PW_All_Staff; that service is not built yet, so the coordinator owns this one.
    private static Contact personFor(User staff, String lastName) {
        Contact result;
        System.runAs(staff) {
            result = person(lastName);
        }
        return result;
    }

    private static Contact person(String lastName) {
        return PW_TestDataFactoryPeople.contact().put('FirstName', 'Test').put('LastName', lastName).insertOne();
    }

    // An Inbound Message from the Contact, sent hoursAgo hours ago, read or not.
    private static PW_Message__c inbound(Id contactId, Integer hoursAgo, Boolean wasRead) {
        return PW_TestDataFactoryEngagement.message()
            .put('PW_Contact__c', contactId)
            .put('PW_Direction__c', 'Inbound')
            .put('PW_Channel__c', 'Email')
            .put('PW_Status__c', wasRead ? 'Read' : 'Received')
            .put('PW_Read_At__c', wasRead ? Datetime.now().addHours(-1) : null)
            .put('PW_Body__c', 'Can I bring my son?')
            .put('PW_Thread_Ref__c', 'T-' + contactId)
            .put('PW_Sent_At__c', Datetime.now().addHours(-hoursAgo))
            .insertOne();
    }

    private static PW_ThreadQueryDto query(Boolean unreadOnly, Integer limitCount) {
        PW_ThreadQueryDto result = new PW_ThreadQueryDto();
        result.unreadOnly = unreadOnly;
        result.limitCount = limitCount;
        return result;
    }

    private static PW_StaffReplyDto reply(Id contactId, Id inReplyToId, String bodyText) {
        PW_StaffReplyDto result = new PW_StaffReplyDto();
        result.contactId = contactId;
        result.inReplyToId = inReplyToId;
        result.bodyText = bodyText;
        return result;
    }

    private static String refusalOf(PW_StaffReplyDto input) {
        try {
            service().replyToVolunteer(input);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    // --- listThreads --------------------------------------------------------------------------------

    @IsTest
    static void conversationsForTheMessagesScreen() {
        Contact ava = person('Reed');
        Contact ben = person('Ortiz');
        inbound(ava.Id, 1, false);
        inbound(ben.Id, 48, true);
        List<PW_ThreadViewDto> threads;
        System.runAs(coordinator()) {
            threads = service().listThreads(query(false, 50));
        }
        Assert.areEqual(2, threads.size(), 'Two conversations');
        Assert.areEqual(ava.Id, threads[0].contactId, 'Ava first: her message is newest');
        Assert.areEqual(1, threads[0].unread, 'Ava has one unread');
        Assert.areEqual(ben.Id, threads[1].contactId, 'Then Ben');
        Assert.areEqual(0, threads[1].unread, 'Ben has none unread');
        Assert.isFalse(threads[0].messages.isEmpty(), 'A thread carries its messages');
    }

    @IsTest
    static void listThreadsShowsOnlyUnreadWhenAsked() {
        Contact ava = person('Reed');
        Contact ben = person('Ortiz');
        inbound(ava.Id, 1, false);
        inbound(ben.Id, 2, true);
        List<PW_ThreadViewDto> threads;
        System.runAs(coordinator()) {
            threads = service().listThreads(query(true, 50));
        }
        Assert.areEqual(1, threads.size(), 'Only one thread');
        Assert.areEqual(ava.Id, threads[0].contactId, 'Only Ava\'s');
    }

    @IsTest
    static void listThreadsIsRefusedForABadLimit() {
        List<String> refusals = new List<String>();
        System.runAs(coordinator()) {
            for (PW_ThreadQueryDto bad : new List<PW_ThreadQueryDto>{ query(false, 0), query(false, null), null }) {
                try {
                    service().listThreads(bad);
                    refusals.add(null);
                } catch (PW_Exception error) {
                    refusals.add(error.getLabelKey());
                }
            }
        }
        Assert.areEqual(new List<String>{ VALIDATION, VALIDATION, VALIDATION }, refusals, 'Each bad query is refused');
    }

    @IsTest
    static void listThreadsRunsInUserMode() {
        inbound(person('Reed').Id, 1, false);
        User una = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        List<PW_ThreadViewDto> threads = new List<PW_ThreadViewDto>();
        System.runAs(una) {
            try {
                threads = service().listThreads(query(false, 50));
            } catch (Exception error) {
                threads = new List<PW_ThreadViewDto>();
            }
        }
        Assert.areEqual(0, threads.size(), 'No threads, or the call is refused');
    }

    @IsTest
    static void listThreadsWithTwoHundredConversationsStaysInBudget() {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Contact volunteer : PW_TestDataFactoryPeople.contact().insertMany(MANY)) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Message__c.PW_Contact__c => volunteer.Id,
                    PW_Message__c.PW_Direction__c => 'Inbound',
                    PW_Message__c.PW_Status__c => 'Received',
                    PW_Message__c.PW_Body__c => 'Hello',
                    PW_Message__c.PW_Sent_At__c => Datetime.now().addMinutes(-5)
                }
            );
        }
        PW_TestDataFactoryEngagement.message().insertRows(rows);
        List<PW_ThreadViewDto> threads;
        Integer queries;
        Integer saves;
        Integer cpu;
        System.runAs(coordinator()) {
            Test.startTest();
            Integer started = Limits.getCpuTime();
            threads = service().listThreads(query(false, MANY));
            cpu = Limits.getCpuTime() - started;
            queries = Limits.getQueries();
            saves = Limits.getDmlStatements();
            Test.stopTest();
        }
        Assert.areEqual(MANY, threads.size(), '200 threads');
        Assert.isTrue(queries <= 3, 'listThreads should stay within 3 SOQL queries, used ' + queries);
        Assert.areEqual(0, saves, 'listThreads writes nothing');
        Assert.isTrue(cpu <= 1500, 'listThreads should stay within 1500 ms CPU, used ' + cpu);
    }

    // --- replyToVolunteer ---------------------------------------------------------------------------

    @IsTest
    static void aCoordinatorAnswersAVolunteerOnTheThread() {
        RecordingSends sends = recordSends();
        User staff = coordinator();
        Contact ava = personFor(staff, 'Reed');
        PW_Message__c question = inbound(ava.Id, 1, false);
        PW_MessageViewDto view;
        Integer queries;
        Integer saves;
        System.runAs(staff) {
            Test.startTest();
            view = service().replyToVolunteer(reply(ava.Id, question.Id, 'Yes, if he is 12 or older.'));
            queries = Limits.getQueries();
            saves = Limits.getDmlStatements();
            Test.stopTest();
        }
        Assert.areEqual('Outbound', view.direction, 'An Outbound view');
        Assert.areEqual(ava.Id, view.contactId, 'For Ava');
        Assert.areEqual(1, sends.sent.size(), 'One email goes through Messaging.sendTemplated (A21)');
        PW_TemplatedSendDto send = sends.sent[0];
        Assert.areEqual(STAFF_REPLY, send.templateKey, 'The Staff Reply template');
        Assert.areEqual(ava.Id, send.contactId, 'To Ava');
        String sendJson = JSON.serialize(send);
        Assert.isTrue(sendJson.contains('"threadRef":"T-' + ava.Id + '"'), 'It joins Ava\'s thread: ' + sendJson);
        Assert.isTrue(sendJson.contains('Yes, if he is 12 or older.'), 'It carries the reply text');
        Assert.areEqual(
            'Read',
            [SELECT PW_Status__c FROM PW_Message__c WHERE Id = :question.Id].PW_Status__c,
            'Answering marks Ava\'s unread message Read (A22)'
        );
        Assert.isTrue(queries <= 3, 'replyToVolunteer should stay within 3 SOQL queries, used ' + queries);
        Assert.isTrue(saves <= 2, 'replyToVolunteer should stay within 2 DML statements, used ' + saves);
    }

    @IsTest
    static void replyIsRefusedAtTheDailyEmailLimit() {
        RecordingSends sends = recordSends();
        sends.failWith = DAILY_LIMIT;
        User staff = coordinator();
        Contact ava = personFor(staff, 'Reed');
        PW_Message__c question = inbound(ava.Id, 1, false);
        String refusal;
        System.runAs(staff) {
            refusal = refusalOf(reply(ava.Id, question.Id, 'Yes.'));
        }
        Assert.areEqual(DAILY_LIMIT, refusal, 'The daily limit is reached');
    }

    @IsTest
    static void replyIsRefusedWhenEmpty() {
        RecordingSends sends = recordSends();
        User staff = coordinator();
        Contact ava = personFor(staff, 'Reed');
        List<String> refusals = new List<String>();
        System.runAs(staff) {
            refusals.add(refusalOf(reply(ava.Id, null, ' ')));
            refusals.add(refusalOf(reply(ava.Id, null, null)));
            refusals.add(refusalOf(reply(null, null, 'Yes.')));
            refusals.add(refusalOf(null));
        }
        Assert.areEqual(
            new List<String>{ VALIDATION, VALIDATION, VALIDATION, VALIDATION },
            refusals,
            'Blank text, no person, or no reply is refused'
        );
        Assert.areEqual(0, sends.sent.size(), 'Nothing is sent');
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Message__c LIMIT 10], 'No Message is logged');
    }
}
