/**
 * Tests for PW_MessagingInboxSystem and the portal operations of PW_MessagingInboxService, from the
 * MSG-002 scenarios in score/acceptance/msg.feature: a portal volunteer with no object access reads
 * and writes only messages tied to their own Contact.
 */
@IsTest(testFor='ApexClass:PW_MessagingInboxSystem, ApexClass:PW_MessagingInboxService')
private class PW_MessagingInboxSystemTest {
    private static Integer sent = 0;

    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private static User guestLike() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
    }

    private static Contact volunteer(String lastName) {
        return PW_TestDataFactory.contact().put('FirstName', 'Test').put('LastName', lastName).insertOne();
    }

    private static PW_Message__c message(Id contactId, String status, String body) {
        return PW_TestDataFactoryEngagement.message()
            .withContact(contactId)
            .put('PW_Direction__c', status == 'Received' ? 'Inbound' : 'Outbound')
            .put('PW_Status__c', status)
            .put('PW_Sent_At__c', Datetime.now().addMinutes(-100 + sent++))
            .put('PW_Body__c', body)
            .insertOne();
    }

    private static PW_Identity identityOf(Id contactId) {
        return new PW_Identity(contactId, PW_Identity.MODE_MAGIC_LINK, null);
    }

    private static Integer messageCount() {
        return [SELECT COUNT() FROM PW_Message__c WITH SYSTEM_MODE LIMIT 2000];
    }

    @IsTest
    static void readsOnlyTheVolunteersSentMessages() {
        List<Contact> people;
        PW_Message__c mine;
        PW_Message__c theirs;
        System.runAs(runner()) {
            people = PW_TestDataFactory.createContacts(2);
            mine = PW_TestDataFactoryEngagement.message()
                .withContact(people[0].Id)
                .put('PW_Status__c', 'Sent')
                .put('PW_Sent_At__c', Datetime.now())
                .insertOne();
            PW_TestDataFactoryEngagement.message().withContact(people[0].Id).put('PW_Status__c', 'Queued').insertOne();
            theirs = PW_TestDataFactoryEngagement.message()
                .withContact(people[1].Id)
                .put('PW_Status__c', 'Sent')
                .put('PW_Sent_At__c', Datetime.now())
                .insertOne();
        }
        System.runAs(guestLike()) {
            List<PW_Message__c> found = PW_MessagingInboxSystem.messagesOfContact(people[0].Id, 10);
            Assert.areEqual(1, found.size(), 'Only the volunteer\'s sent message is read');
            Assert.areEqual(mine.Id, found[0].Id, 'It is the volunteer\'s own message');
            Assert.isNotNull(
                PW_MessagingInboxSystem.messageOfContact(mine.Id, people[0].Id),
                'The volunteer may answer their own message'
            );
            Assert.isNull(
                PW_MessagingInboxSystem.messageOfContact(theirs.Id, people[0].Id),
                'Someone else\'s message is not found'
            );
            Assert.areEqual(people[0].LastName, PW_MessagingInboxSystem.contactName(people[0].Id), 'The name is read');
            Assert.isNull(PW_MessagingInboxSystem.contactName(mine.Id), 'An Id that is not a Contact has no name');
        }
    }

    @IsTest
    static void savesAMessageWithoutObjectAccess() {
        Contact person;
        System.runAs(runner()) {
            person = volunteer('Reed');
        }
        PW_MessagingInboxSystem.Saved saved;
        System.runAs(guestLike()) {
            saved = PW_MessagingInboxSystem.saveInbound(person.Id, 'Hello', null);
        }
        Assert.areEqual('Test Reed', saved.contactName, 'The name comes back with the message');
        Assert.areEqual(
            1,
            [SELECT COUNT() FROM PW_Message__c WHERE PW_Contact__c = :person.Id WITH SYSTEM_MODE],
            'The message is saved'
        );
    }

    @IsTest
    static void listMyMessagesShowsOnlyTheVolunteersOwn() {
        Contact ava;
        System.runAs(runner()) {
            ava = volunteer('Reed');
            Contact ben = volunteer('Ortiz');
            message(ava.Id, 'Received', 'Can I bring my son?');
            message(ava.Id, 'Sent', 'Yes.');
            message(ava.Id, 'Stopped', 'Stopped bulk send');
            message(ben.Id, 'Sent', 'For Ben');
        }
        List<PW_MessageViewDto> views;
        System.runAs(guestLike()) {
            Test.startTest();
            views = new PW_MessagingInboxService().listMyMessages(identityOf(ava.Id));
            Assert.areEqual(1, Limits.getQueries(), 'listMyMessages uses one query');
            Test.stopTest();
        }
        Assert.areEqual(2, views.size(), 'Ava sees her two messages');
        Assert.areEqual('Can I bring my son?', views[0].preview, 'The oldest message comes first');
        for (PW_MessageViewDto view : views) {
            Assert.areEqual(ava.Id, view.contactId, 'Every message is Ava\'s');
            Assert.areEqual('Test Reed', view.contactName, 'Every message names Ava');
        }
    }

    @IsTest
    static void replyAsVolunteerLogsAnInboundPortalMessage() {
        Contact ava;
        PW_Message__c earlier;
        System.runAs(runner()) {
            ava = volunteer('Reed');
            earlier = message(ava.Id, 'Sent', 'See you Saturday');
        }
        PW_MessageViewDto fresh;
        PW_MessageViewDto answer;
        System.runAs(guestLike()) {
            PW_MessagingInboxService service = new PW_MessagingInboxService();
            fresh = service.replyAsVolunteer(identityOf(ava.Id), 'I will be 10 minutes late.', null);
            answer = service.replyAsVolunteer(identityOf(ava.Id), 'Thanks', earlier.Id);
        }
        Assert.areEqual('Inbound', fresh.direction, 'The volunteer writes in');
        Assert.areEqual('Test Reed', fresh.contactName, 'The view names Ava');
        PW_Message__c logged = [
            SELECT PW_Channel__c, PW_Status__c, PW_Body__c, PW_Contact__c
            FROM PW_Message__c
            WHERE Id = :fresh.messageId
            WITH SYSTEM_MODE
        ];
        Assert.areEqual('Portal', logged.PW_Channel__c, 'It came through the portal');
        Assert.areEqual('Received', logged.PW_Status__c, 'It is received');
        Assert.areEqual('I will be 10 minutes late.', logged.PW_Body__c, 'The words are logged');
        Assert.areEqual(ava.Id, logged.PW_Contact__c, 'It is logged for Ava');
        PW_Message__c threaded = [
            SELECT PW_Thread_Ref__c
            FROM PW_Message__c
            WHERE Id = :answer.messageId
            WITH SYSTEM_MODE
        ];
        Assert.areEqual(
            String.valueOf(earlier.Id),
            threaded.PW_Thread_Ref__c,
            'An answer joins the earlier message\'s thread'
        );
    }

    @IsTest
    static void replyAsVolunteerCannotAnswerSomeoneElsesThread() {
        Contact ava;
        PW_Message__c bensNote;
        System.runAs(runner()) {
            ava = volunteer('Reed');
            bensNote = message(volunteer('Ortiz').Id, 'Sent', 'Private note to Ben');
        }
        System.runAs(guestLike()) {
            for (Id target : new List<Id>{ bensNote.Id, ava.Id }) {
                try {
                    new PW_MessagingInboxService().replyAsVolunteer(identityOf(ava.Id), 'Hi', target);
                    Assert.fail('Answering someone else\'s message should be refused');
                } catch (PW_Exception.NotAuthorizedException error) {
                    Assert.areEqual('PW_Error_Not_Authorized', error.getLabelKey(), 'It is not authorized');
                }
            }
        }
        Assert.areEqual(1, messageCount(), 'No message is logged');
    }

    @IsTest
    static void replyAsVolunteerRefusesAnEmptyMessageAndAKioskSession() {
        Contact ava;
        System.runAs(runner()) {
            ava = volunteer('Reed');
        }
        System.runAs(guestLike()) {
            PW_MessagingInboxService service = new PW_MessagingInboxService();
            try {
                service.replyAsVolunteer(identityOf(ava.Id), '', null);
                Assert.fail('An empty message should be refused');
            } catch (PW_Exception.ValidationException error) {
                Assert.areEqual('PW_Error_Validation', error.getLabelKey(), 'An empty message is a validation error');
            }
            PW_Identity kiosk = new PW_Identity(ava.Id, PW_Identity.MODE_KIOSK, null);
            Test.startTest();
            for (Integer i = 0; i < 2; i++) {
                try {
                    if (i == 0) {
                        service.replyAsVolunteer(kiosk, 'Hi', null);
                    } else {
                        service.listMyMessages(null);
                    }
                    Assert.fail('A session without the self scope should be refused');
                } catch (PW_Exception.NotAuthorizedException error) {
                    Assert.areEqual(0, Limits.getQueries(), 'No query runs before the session is checked');
                }
            }
            Test.stopTest();
        }
        Assert.areEqual(0, messageCount(), 'No message is logged');
    }

    @IsTest
    static void replyAsVolunteerIsRateLimited() {
        Contact ava;
        System.runAs(runner()) {
            ava = volunteer('Reed');
        }
        System.runAs(guestLike()) {
            PW_MessagingInboxService service = new PW_MessagingInboxService();
            for (Integer i = 0; i < PW_MessagingInboxSystem.REPLIES_PER_CONTACT; i++) {
                service.replyAsVolunteer(identityOf(ava.Id), 'Message ' + i, null);
            }
            try {
                service.replyAsVolunteer(identityOf(ava.Id), 'One more', null);
                Assert.fail('The message past the limit should be refused');
            } catch (PW_Exception.RateLimitedException error) {
                Assert.areEqual('PW_Error_Rate_Limited', error.getLabelKey(), 'It is rate limited');
            }
        }
        Assert.areEqual(
            PW_MessagingInboxSystem.REPLIES_PER_CONTACT,
            messageCount(),
            'The message past the limit is not logged'
        );
    }
}
