/**
 * Tests for PW_MessagingInboxService, from the MSG-002 scenarios in score/acceptance/msg.feature:
 * the Messages screen's conversations and a coordinator's reply. The portal operations are tested
 * in PW_MessagingInboxSystemTest.
 */
@IsTest(testFor='ApexClass:PW_MessagingInboxService')
private class PW_MessagingInboxServiceTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private static User coordinator() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
    }

    private static User noAccess() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
    }

    private static Contact volunteer(String lastName) {
        return PW_TestDataFactory.contact().put('FirstName', 'Test').put('LastName', lastName).insertOne();
    }

    private static PW_Message__c message(Id contactId, String status, Datetime sentAt) {
        return PW_TestDataFactoryEngagement.message()
            .withContact(contactId)
            .put('PW_Direction__c', status == 'Sent' ? 'Outbound' : 'Inbound')
            .put('PW_Status__c', status)
            .put('PW_Sent_At__c', sentAt)
            .put('PW_Body__c', status + ' ' + sentAt.getTime())
            .insertOne();
    }

    private static PW_ThreadQueryDto query(Boolean unreadOnly, Integer limitCount) {
        PW_ThreadQueryDto query = new PW_ThreadQueryDto();
        query.unreadOnly = unreadOnly;
        query.limitCount = limitCount;
        return query;
    }

    private static Integer messageCount() {
        return [SELECT COUNT() FROM PW_Message__c WITH SYSTEM_MODE LIMIT 2000];
    }

    private static String labelKeyOf(Exception error) {
        return error instanceof PW_Exception ? ((PW_Exception) error).getLabelKey() : error.getMessage();
    }

    @IsTest
    static void listThreadsShowsNewestConversationFirstWithUnreadCounts() {
        User casey = coordinator();
        Contact ava;
        Contact ben;
        System.runAs(casey) {
            ava = volunteer('Reed');
            ben = volunteer('Ortiz');
            message(ava.Id, 'Received', Datetime.now().addHours(-1));
            message(ben.Id, 'Read', Datetime.now().addDays(-2));
        }
        List<PW_ThreadViewDto> threads;
        System.runAs(casey) {
            Test.startTest();
            threads = new PW_MessagingInboxService().listThreads(query(false, 50));
            Test.stopTest();
        }
        Assert.areEqual(2, threads.size(), 'Both conversations should show');
        Assert.areEqual(ava.Id, threads[0].contactId, 'The newest conversation comes first');
        Assert.areEqual(1, threads[0].unread, 'Ava has one unread message');
        Assert.areEqual('Test Reed', threads[0].contactName, 'The thread carries the person\'s name');
        Assert.areEqual('Test Reed', threads[0].messages[0].contactName, 'Each message carries the person\'s name');
        Assert.areEqual(ben.Id, threads[1].contactId, 'Ben comes second');
        Assert.areEqual(0, threads[1].unread, 'Ben\'s message was read');
    }

    @IsTest
    static void listThreadsShowsOnlyUnreadWhenAsked() {
        User casey = coordinator();
        Contact ava;
        System.runAs(casey) {
            ava = volunteer('Reed');
            Contact ben = volunteer('Ortiz');
            message(ava.Id, 'Received', Datetime.now().addHours(-3));
            message(ben.Id, 'Read', Datetime.now().addHours(-1));
            message(ben.Id, 'Sent', Datetime.now());
        }
        List<PW_ThreadViewDto> threads;
        System.runAs(casey) {
            threads = new PW_MessagingInboxService().listThreads(query(true, 50));
        }
        Assert.areEqual(1, threads.size(), 'Only the unread conversation should show');
        Assert.areEqual(ava.Id, threads[0].contactId, 'Ava has the unread message');
    }

    @IsTest
    static void listThreadsFindsByNameAndStopsAtTheLimit() {
        User casey = coordinator();
        System.runAs(casey) {
            message(volunteer('Reed').Id, 'Received', Datetime.now().addHours(-1));
            message(volunteer('Ortiz').Id, 'Received', Datetime.now().addHours(-2));
            message(volunteer('100%_Lane').Id, 'Received', Datetime.now().addHours(-3));
        }
        PW_ThreadQueryDto byName = query(false, 50);
        byName.searchText = 'ortiz';
        PW_ThreadQueryDto byWildcard = query(false, 50);
        byWildcard.searchText = '%_';
        System.runAs(casey) {
            PW_MessagingInboxService service = new PW_MessagingInboxService();
            Assert.areEqual(1, service.listThreads(byName).size(), 'Search should find Ortiz only');
            Assert.areEqual(1, service.listThreads(byWildcard).size(), 'Wildcards in the search are matched as text');
            Assert.areEqual(2, service.listThreads(query(false, 2)).size(), 'limitCount caps the conversations');
        }
    }

    @IsTest
    static void listThreadsRefusesABadQuery() {
        PW_ThreadQueryDto longSearch = query(false, 10);
        longSearch.searchText = 'x'.repeat(81);
        List<PW_ThreadQueryDto> bad = new List<PW_ThreadQueryDto>{
            null,
            query(false, 0),
            query(false, 201),
            query(false, null),
            longSearch
        };
        System.runAs(coordinator()) {
            for (PW_ThreadQueryDto each : bad) {
                try {
                    new PW_MessagingInboxService().listThreads(each);
                    Assert.fail('A bad query should be refused');
                } catch (PW_Exception.ValidationException error) {
                    Assert.areEqual('PW_Error_Validation', error.getLabelKey(), 'A bad query is a validation error');
                }
            }
        }
    }

    @IsTest
    static void listThreadsRunsInUserMode() {
        User una = noAccess();
        System.runAs(runner()) {
            message(volunteer('Reed').Id, 'Received', Datetime.now());
        }
        System.runAs(una) {
            Assert.areEqual(
                0,
                new PW_MessagingInboxService().listThreads(query(false, 50)).size(),
                'A user without Portwood access sees no threads'
            );
        }
    }

    @IsTest
    static void listThreadsWith200ConversationsStaysInBudget() {
        User casey = coordinator();
        System.runAs(casey) {
            List<Contact> people = PW_TestDataFactory.createContacts(200);
            List<Map<Schema.SObjectField, Object>> rows = new List<Map<Schema.SObjectField, Object>>();
            for (Integer i = 0; i < people.size(); i++) {
                rows.add(
                    new Map<Schema.SObjectField, Object>{
                        PW_Message__c.PW_Contact__c => people[i].Id,
                        PW_Message__c.PW_Direction__c => 'Inbound',
                        PW_Message__c.PW_Status__c => 'Received',
                        PW_Message__c.PW_Sent_At__c => Datetime.now().addMinutes(-i),
                        PW_Message__c.PW_Body__c => 'Message ' + i
                    }
                );
            }
            PW_TestDataFactoryEngagement.message().insertRows(rows);
        }
        System.runAs(casey) {
            Test.startTest();
            List<PW_ThreadViewDto> threads = new PW_MessagingInboxService().listThreads(query(false, 200));
            Assert.areEqual(200, threads.size(), 'Every conversation should show');
            Assert.isTrue(Limits.getQueries() <= 3, 'listThreads uses at most 3 queries');
            Assert.areEqual(0, Limits.getDmlStatements(), 'listThreads changes nothing');
            Assert.isTrue(Limits.getCpuTime() <= 1500, 'listThreads stays within 1500 ms of CPU');
            Test.stopTest();
        }
    }

    @IsTest
    static void replyToVolunteerIsLoggedOnTheThread() {
        User casey = coordinator();
        Contact ava;
        PW_Message__c question;
        System.runAs(casey) {
            ava = volunteer('Reed');
            question = PW_TestDataFactoryEngagement.message()
                .withContact(ava.Id)
                .put('PW_Direction__c', 'Inbound')
                .put('PW_Status__c', 'Received')
                .put('PW_Sent_At__c', Datetime.now())
                .put('PW_Body__c', 'Can I bring my son?')
                .put('PW_Thread_Ref__c', 'T-1')
                .insertOne();
        }
        PW_StaffReplyDto reply = new PW_StaffReplyDto();
        reply.contactId = ava.Id;
        reply.inReplyToId = question.Id;
        reply.bodyText = 'Yes, if he is 12 or older.';
        PW_MessageViewDto view;
        System.runAs(casey) {
            Test.startTest();
            view = new PW_MessagingInboxService().replyToVolunteer(reply);
            Assert.isTrue(
                Limits.getDmlStatements() <= 2,
                'replyToVolunteer logs the reply, and marks unread messages read in a second save'
            );
            Assert.isTrue(
                Limits.getQueries() <= 4,
                'replyToVolunteer uses at most 4 queries, one of them the send path reading the Contact'
            );
            Test.stopTest();
        }
        Assert.areEqual('Outbound', view.direction, 'The reply goes out');
        Assert.areEqual(ava.Id, view.contactId, 'The reply is for Ava');
        PW_Message__c answered = [
            SELECT PW_Status__c, PW_Read_At__c
            FROM PW_Message__c
            WHERE Id = :question.Id
            WITH SYSTEM_MODE
        ];
        Assert.areEqual('Read', answered.PW_Status__c, 'Answering marks the question read');
        Assert.isNotNull(answered.PW_Read_At__c, 'Read At is set');
        Assert.areEqual('Test Reed', view.contactName, 'The view names Ava');
        PW_Message__c logged = [
            SELECT PW_Thread_Ref__c, PW_Sent_By__c, PW_Body__c, PW_Template_Name__c, PW_Direction__c
            FROM PW_Message__c
            WHERE Id = :view.messageId
            WITH SYSTEM_MODE
        ];
        Assert.areEqual('T-1', logged.PW_Thread_Ref__c, 'The reply joins the thread');
        Assert.areEqual(casey.Id, logged.PW_Sent_By__c, 'The coordinator sent it');
        Assert.areEqual('Yes, if he is 12 or older.', logged.PW_Body__c, 'The words are logged');
        Assert.areEqual('PW_Staff_Reply', logged.PW_Template_Name__c, 'The reply uses the staff reply template');
    }

    @IsTest
    static void answeringMarksReadAMessageTheCoordinatorDoesNotOwn() {
        User casey = coordinator();
        Contact ava;
        System.runAs(casey) {
            ava = volunteer('Reed');
        }
        // The portal saves what volunteers write, so the coordinator never owns it, and Messages
        // are never shared (A23).
        PW_Message__c question = message(ava.Id, 'Received', Datetime.now().addHours(-1));
        PW_StaffReplyDto reply = new PW_StaffReplyDto();
        reply.contactId = ava.Id;
        reply.inReplyToId = question.Id;
        reply.bodyText = 'Yes.';
        System.runAs(casey) {
            new PW_MessagingInboxService().replyToVolunteer(reply);
        }
        Assert.areEqual(
            'Read',
            [SELECT PW_Status__c FROM PW_Message__c WHERE Id = :question.Id WITH SYSTEM_MODE].PW_Status__c,
            'The question is marked Read'
        );
    }

    @IsTest
    static void replyToVolunteerWithoutAnEarlierMessageStartsAThread() {
        User casey = coordinator();
        Contact ava;
        System.runAs(casey) {
            // An opted-out person may still get a direct answer.
            ava = PW_TestDataFactory.contact().put('LastName', 'Lane').put('HasOptedOutOfEmail', true).insertOne();
        }
        PW_StaffReplyDto reply = new PW_StaffReplyDto();
        reply.contactId = ava.Id;
        reply.bodyText = 'Welcome!';
        System.runAs(casey) {
            PW_MessageViewDto view = new PW_MessagingInboxService().replyToVolunteer(reply);
            PW_Message__c logged = [
                SELECT PW_Thread_Ref__c
                FROM PW_Message__c
                WHERE Id = :view.messageId
                WITH SYSTEM_MODE
            ];
            Assert.isNotNull(logged.PW_Thread_Ref__c, 'A new thread gets a key');
        }
    }

    @IsTest
    static void replyToVolunteerIsRefusedAtTheDailyLimit() {
        User casey = coordinator();
        Contact ava;
        System.runAs(casey) {
            ava = volunteer('Reed');
        }
        PW_StaffReplyDto reply = new PW_StaffReplyDto();
        reply.contactId = ava.Id;
        reply.bodyText = 'Yes.';
        PW_MessagingSendsService.capacityOverride = 0;
        System.runAs(casey) {
            // The refusal reaches the caller as an exception, which rolls its save back; the
            // savepoint stands in for that here, since the test catches the exception.
            Savepoint beforeReply = Database.setSavepoint();
            try {
                new PW_MessagingInboxService().replyToVolunteer(reply);
                Assert.fail('The reply should be refused at the daily limit');
            } catch (PW_Exception error) {
                Database.rollback(beforeReply);
                Assert.areEqual('PW_Error_Msg_Daily_Limit', error.getLabelKey(), 'The daily limit is named');
            }
        }
        Assert.areEqual(0, messageCount(), 'No message is logged');
    }

    @IsTest
    static void replyToVolunteerRefusesBadReplies() {
        User casey = coordinator();
        Contact ava;
        Contact ben;
        PW_Message__c bensMessage;
        System.runAs(casey) {
            ava = volunteer('Reed');
            ben = volunteer('Ortiz');
            bensMessage = message(ben.Id, 'Received', Datetime.now());
        }
        PW_StaffReplyDto blank = new PW_StaffReplyDto();
        blank.contactId = ava.Id;
        blank.bodyText = '  ';
        PW_StaffReplyDto wrongThread = new PW_StaffReplyDto();
        wrongThread.contactId = ava.Id;
        wrongThread.inReplyToId = bensMessage.Id;
        wrongThread.bodyText = 'Hi';
        PW_StaffReplyDto notAContact = new PW_StaffReplyDto();
        notAContact.contactId = bensMessage.Id;
        notAContact.bodyText = 'Hi';
        System.runAs(casey) {
            for (PW_StaffReplyDto reply : new List<PW_StaffReplyDto>{ null, blank, wrongThread, notAContact }) {
                try {
                    new PW_MessagingInboxService().replyToVolunteer(reply);
                    Assert.fail('A bad reply should be refused');
                } catch (PW_Exception error) {
                    Assert.areEqual('PW_Error_Validation', labelKeyOf(error), 'A bad reply is a validation error');
                }
            }
        }
        Assert.areEqual(1, messageCount(), 'No message is logged');
    }
}
