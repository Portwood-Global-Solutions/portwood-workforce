// MSG-002 tests written apart from the code, from score/contracts/messaging.yaml and the @card:MSG-002
// @guest scenarios in score/acceptance/msg.feature as they stand on m0/slice-plan (A21): listMyMessages
// and replyAsVolunteer, called the way the portal calls them, through PW_GuestMessagingResource.
@IsTest(testFor='ApexClass:PW_MessagingInboxService, ApexClass:PW_MessagingInboxSystem')
private class PW_MessagingInboxPortalSpecTest {
    private static final String NOT_AUTHORIZED = 'PW_Error_Not_Authorized';
    private static final String NOT_FOUND = 'PW_Error_Not_Found';
    private static final String VALIDATION = 'PW_Error_Validation';
    private static final String RATE_LIMITED = 'PW_Error_Rate_Limited';
    private static final Integer MOST_TRIES = 20;

    private static String signIn(Id contactId, String mode) {
        return signInWith(contactId, PW_Portal_Session__c.PW_Mode__c, mode);
    }

    // Saves a session for the Contact with one field set, and answers the value the portal sends.
    private static String signInWith(Id contactId, SObjectField field, Object value) {
        String sessionValue = PW_Digest.randomUrlValue();
        Map<SObjectField, Object> row = new Map<SObjectField, Object>{
            PW_Portal_Session__c.PW_Contact__c => contactId,
            PW_Portal_Session__c.PW_Session_Digest__c => PW_Digest.sha256Hex(sessionValue),
            PW_Portal_Session__c.PW_Mode__c => PW_Identity.MODE_MAGIC_LINK
        };
        row.put(field, value);
        PW_TestDataFactory.createPortalSessions(new List<Map<SObjectField, Object>>{ row });
        return sessionValue;
    }

    // The portal runs as the site guest user: no object access, only the PW_Guest Apex classes.
    private static User visitor() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Guest' });
    }

    private static RestResponse call(String operation, Map<String, Object> body) {
        PW_RestTestSupport.prepare('/portwood/v1/messaging/' + operation, body);
        PW_GuestMessagingResource.handle();
        return RestContext.response;
    }

    private static PW_Message__c message(Id contactId, String direction, String body) {
        return PW_TestDataFactoryEngagement.message()
            .put('PW_Contact__c', contactId)
            .put('PW_Direction__c', direction)
            .put('PW_Status__c', direction == 'Inbound' ? 'Received' : 'Sent')
            .put('PW_Body__c', body)
            .put('PW_Thread_Ref__c', 'T-' + contactId)
            .put('PW_Sent_At__c', Datetime.now().addHours(-1))
            .insertOne();
    }

    private static Map<String, Object> reply(String session, String bodyText, Id inReplyToId) {
        return new Map<String, Object>{ 'session' => session, 'bodyText' => bodyText, 'inReplyToId' => inReplyToId };
    }

    private static Integer messagesOf(Id contactId) {
        return [SELECT COUNT() FROM PW_Message__c WHERE PW_Contact__c = :contactId];
    }

    // --- listMyMessages -----------------------------------------------------------------------------

    @IsTest
    static void theSignedInVolunteersConversationWithTheOrg() {
        List<Contact> people = PW_TestDataFactoryPeople.contact().insertMany(2);
        Contact ava = people[0];
        message(ava.Id, 'Inbound', 'Can I bring my son?');
        message(ava.Id, 'Outbound', 'Yes.');
        message(people[1].Id, 'Inbound', 'Private note to Ben');
        String session = signIn(ava.Id, PW_Identity.MODE_MAGIC_LINK);
        RestResponse response;
        Integer queries;
        System.runAs(visitor()) {
            Test.startTest();
            response = call('listMyMessages', new Map<String, Object>{ 'session' => session });
            queries = Limits.getQueries();
            Test.stopTest();
        }
        Assert.areEqual(200, response.statusCode, 'Ava gets her messages');
        List<Object> views = (List<Object>) JSON.deserializeUntyped(response.responseBody.toString());
        Assert.areEqual(2, views.size(), 'Two messages');
        for (Object item : views) {
            Assert.areEqual(String.valueOf(ava.Id), ((Map<String, Object>) item).get('contactId'), 'Both for Ava');
        }
        Assert.isFalse(response.responseBody.toString().contains('Private note to Ben'), 'Nothing of Ben\'s');
        Assert.isTrue(queries <= 2, 'The session lookup and 1 query, used ' + queries);
    }

    // --- replyAsVolunteer ---------------------------------------------------------------------------

    @IsTest
    static void theSignedInVolunteerWritesToTheOrg() {
        Contact ava = PW_TestDataFactoryPeople.contact().insertOne();
        String session = signIn(ava.Id, PW_Identity.MODE_MAGIC_LINK);
        RestResponse response;
        System.runAs(visitor()) {
            response = call('replyAsVolunteer', reply(session, 'I will be 10 minutes late.', null));
        }
        Assert.areEqual(200, response.statusCode, 'Saved: ' + response.responseBody.toString());
        Map<String, Object> view = (Map<String, Object>) JSON.deserializeUntyped(response.responseBody.toString());
        Assert.areEqual('Inbound', view.get('direction'), 'An Inbound view');
        PW_Message__c saved = [
            SELECT PW_Direction__c, PW_Channel__c, PW_Status__c, PW_Body__c
            FROM PW_Message__c
            WHERE PW_Contact__c = :ava.Id
        ];
        Assert.areEqual('Inbound', saved.PW_Direction__c, 'Inbound');
        Assert.areEqual('Portal', saved.PW_Channel__c, 'Channel Portal');
        Assert.areEqual('Received', saved.PW_Status__c, 'Status Received');
        Assert.areEqual('I will be 10 minutes late.', saved.PW_Body__c, 'Body');
    }

    @IsTest
    static void aVolunteerCannotReplyOnAnotherPersonsThread() {
        List<Contact> people = PW_TestDataFactoryPeople.contact().insertMany(2);
        PW_Message__c bens = message(people[1].Id, 'Outbound', 'Private note to Ben');
        String session = signIn(people[0].Id, PW_Identity.MODE_MAGIC_LINK);
        RestResponse response;
        RestResponse still;
        System.runAs(visitor()) {
            response = call('replyAsVolunteer', reply(session, 'Hi', bens.Id));
            still = call('listMyMessages', new Map<String, Object>{ 'session' => session });
        }
        Assert.areEqual(404, response.statusCode, 'HTTP 404 (A21)');
        Assert.areEqual(NOT_FOUND, PW_RestTestSupport.labelOf(response), 'Ben\'s message is not found for Ava');
        Assert.areEqual(0, messagesOf(people[0].Id), 'No Message is logged for Ava');
        Assert.areEqual(1, messagesOf(people[1].Id), 'Ben\'s thread is unchanged');
        Assert.areEqual(200, still.statusCode, 'Ava stays signed in');
    }

    @IsTest
    static void replyAsVolunteerIsRefusedForAnEmptyMessage() {
        Contact ava = PW_TestDataFactoryPeople.contact().insertOne();
        String session = signIn(ava.Id, PW_Identity.MODE_MAGIC_LINK);
        List<RestResponse> responses = new List<RestResponse>();
        System.runAs(visitor()) {
            responses.add(call('replyAsVolunteer', reply(session, ' ', null)));
            responses.add(call('replyAsVolunteer', reply(session, null, null)));
            responses.add(call('replyAsVolunteer', reply(session, 'x'.repeat(32769), null)));
        }
        for (RestResponse response : responses) {
            Assert.areEqual(400, response.statusCode, 'HTTP 400');
            Assert.areEqual(VALIDATION, PW_RestTestSupport.labelOf(response), 'Something needs a fix');
        }
        Assert.areEqual(0, messagesOf(ava.Id), 'No Message is logged');
    }

    @IsTest
    static void replyAsVolunteerIsRateLimited() {
        Contact ava = PW_TestDataFactoryPeople.contact().insertOne();
        String session = signIn(ava.Id, PW_Identity.MODE_MAGIC_LINK);
        RestResponse last;
        Integer tries = 0;
        System.runAs(visitor()) {
            Test.startTest();
            do {
                last = call('replyAsVolunteer', reply(session, 'One more', null));
                tries++;
            } while (last.statusCode == 200 && tries < MOST_TRIES);
            Test.stopTest();
        }
        Assert.areEqual(429, last.statusCode, 'Past the limit: HTTP 429 within ' + MOST_TRIES + ' tries');
        Assert.areEqual(RATE_LIMITED, PW_RestTestSupport.labelOf(last), 'Too many tries');
        Assert.areEqual(tries - 1, messagesOf(ava.Id), 'The refused message is not logged');
    }

    // --- sessions -----------------------------------------------------------------------------------

    @IsTest
    static void refusesAMissingExpiredRevokedForgedOrKioskSession() {
        Contact ava = PW_TestDataFactoryPeople.contact().insertOne();
        String expired = signInWith(ava.Id, PW_Portal_Session__c.PW_Expires_At__c, Datetime.now().addMinutes(-1));
        String revoked = signInWith(ava.Id, PW_Portal_Session__c.PW_Revoked__c, true);
        String kiosk = signIn(ava.Id, PW_Identity.MODE_KIOSK);
        List<String> sessions = new List<String>{ null, '', expired, revoked, PW_Digest.randomUrlValue(), kiosk };
        User guest = visitor();
        List<RestResponse> responses = new List<RestResponse>();
        Integer queries;
        System.runAs(guest) {
            Test.startTest();
            for (String session : sessions) {
                responses.add(call('listMyMessages', new Map<String, Object>{ 'session' => session }));
                responses.add(call('replyAsVolunteer', reply(session, 'Hi', null)));
            }
            queries = Limits.getQueries();
            Test.stopTest();
        }
        Assert.areEqual(12, responses.size(), 'Two calls for each of six sessions');
        for (RestResponse response : responses) {
            Assert.areEqual(401, response.statusCode, 'HTTP 401');
            Assert.areEqual(NOT_AUTHORIZED, PW_RestTestSupport.labelOf(response), 'Not authorized');
        }
        Assert.isTrue(queries <= 12, 'At most the session lookup runs for each call, used ' + queries);
        Assert.areEqual(0, messagesOf(ava.Id), 'No Message is logged');
    }
}
