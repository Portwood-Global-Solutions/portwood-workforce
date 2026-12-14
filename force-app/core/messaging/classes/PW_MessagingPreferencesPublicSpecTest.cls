// MSG-003 tests written apart from the code, from score/contracts/messaging.yaml and the @card:MSG-003
// @public scenarios in score/acceptance/msg.feature as they stand on m0/slice-plan (A21, A22, A25):
// applyOneClick through PW_GuestMessagingResource, and renderCalendarFeed through
// PW_GuestCalendarFeedResource, both with no session.
@IsTest(
    testFor='ApexClass:PW_MessagingPreferencesService, ApexClass:PW_MessagingPreferencesSystem, ApexClass:PW_GuestCalendarFeedResource'
)
private class PW_MessagingPreferencesPublicSpecTest {
    private static final String LINK_USED = 'PW_Error_Msg_Link_Used';
    private static final String NOT_FOUND = 'PW_Error_Not_Found';
    private static final String RATE_LIMITED = 'PW_Error_Rate_Limited';
    private static final Integer MOST_TRIES = 31;

    // Ava, her Assignment on a shift, and the secret behind the one-click links in her reminder.
    private class Reminder {
        Contact person;
        PW_Assignment__c assignment;
        String secret;
    }

    // The public site user: no object access, only the PW_Guest Apex classes.
    private static User visitor() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Guest' });
    }

    private static Reminder reminder(String assignmentStatus) {
        Reminder result = new Reminder();
        result.person = PW_TestDataFactoryPeople.contact().put('PW_Email_Opt_In__c', true).insertOne();
        result.assignment = PW_TestDataFactoryScheduling.assignment()
            .put('PW_Contact__c', result.person.Id)
            .put('PW_Status__c', assignmentStatus)
            .insertOne();
        result.secret = PW_Digest.randomUrlValue();
        PW_TestDataFactoryEngagement.message()
            .put('PW_Contact__c', result.person.Id)
            .put('PW_Status__c', 'Sent')
            .put('PW_Template_Name__c', 'PW_Shift_Reminder')
            .put('PW_Related_Record_Id__c', String.valueOf(result.assignment.Id))
            .put('PW_Link_Digest__c', PW_MessagingPreferencesService.linkDigest(result.secret))
            .put('PW_Link_Expires_On__c', Datetime.now().addDays(2))
            .insertOne();
        return result;
    }

    private static RestResponse click(String actionKey) {
        PW_RestTestSupport.prepare(
            '/portwood/v1/messaging/applyOneClick',
            new Map<String, Object>{ 'actionKey' => actionKey }
        );
        PW_GuestMessagingResource.handle();
        return RestContext.response;
    }

    private static RestResponse feed(String feedKey) {
        PW_RestTestSupport.prepare('/portwood/v1/calendar/' + feedKey, new Map<String, Object>());
        RestContext.request.httpMethod = 'GET';
        PW_GuestCalendarFeedResource.feed();
        return RestContext.response;
    }

    private static PW_Assignment__c reread(Id assignmentId) {
        return [SELECT PW_Status__c, PW_Cancelled_On__c FROM PW_Assignment__c WHERE Id = :assignmentId];
    }

    // --- applyOneClick ------------------------------------------------------------------------------

    @IsTest
    static void confirmFromASingleUseLink() {
        Reminder ava = reminder('Requested');
        RestResponse response;
        System.runAs(visitor()) {
            response = click(PW_MessagingPreferencesService.oneClickKey(ava.secret, 'Confirm'));
        }
        Assert.areEqual(200, response.statusCode, 'Done: ' + response.responseBody.toString());
        Map<String, Object> result = (Map<String, Object>) JSON.deserializeUntyped(response.responseBody.toString());
        Assert.areEqual('Confirm', result.get('action'), 'action Confirm');
        Assert.areEqual(true, result.get('done'), 'done');
        Assert.areEqual(
            new Set<String>{ 'action', 'done', 'messageKey' },
            result.keySet(),
            'Only action, done, and messageKey'
        );
        Assert.areEqual('Confirmed', reread(ava.assignment.Id).PW_Status__c, 'Ava is Confirmed');
    }

    @IsTest
    static void cancelFromASingleUseLink() {
        Reminder ava = reminder('Confirmed');
        String cancelKey = PW_MessagingPreferencesService.oneClickKey(ava.secret, 'Cancel');
        RestResponse response;
        Integer queries;
        Integer saves;
        System.runAs(visitor()) {
            Test.startTest();
            response = click(cancelKey);
            queries = Limits.getQueries();
            saves = Limits.getDmlStatements();
            Test.stopTest();
        }
        Assert.areEqual(200, response.statusCode, 'Done: ' + response.responseBody.toString());
        PW_Assignment__c saved = reread(ava.assignment.Id);
        Assert.areEqual('Cancelled', saved.PW_Status__c, 'Ava is Cancelled');
        Assert.isNotNull(saved.PW_Cancelled_On__c, 'With a Cancelled On');
        // A25: the rate bucket, Link Used On, the cancel through PW_AssignmentSystem, and its event.
        Assert.isTrue(queries <= 5, 'A one-click Cancel should stay within 5 SOQL queries, used ' + queries);
        Assert.isTrue(saves <= 4, 'A one-click Cancel should stay within 4 DML statements, used ' + saves);
    }

    @IsTest
    static void unsubscribeFromASingleUseLink() {
        Reminder ava = reminder('Confirmed');
        RestResponse response;
        System.runAs(visitor()) {
            response = click(PW_MessagingPreferencesService.oneClickKey(ava.secret, 'Unsubscribe'));
        }
        Assert.areEqual(200, response.statusCode, 'Done: ' + response.responseBody.toString());
        Assert.isFalse(
            [SELECT PW_Email_Opt_In__c FROM Contact WHERE Id = :ava.person.Id].PW_Email_Opt_In__c,
            'News Email Opt-In unchecked'
        );
        Assert.areEqual('Confirmed', reread(ava.assignment.Id).PW_Status__c, 'Her Assignment is unchanged');
    }

    @IsTest
    static void aUsedLinkWorksOnlyOnce() {
        Reminder ava = reminder('Confirmed');
        String cancelKey = PW_MessagingPreferencesService.oneClickKey(ava.secret, 'Cancel');
        RestResponse first;
        RestResponse again;
        System.runAs(visitor()) {
            first = click(cancelKey);
            again = click(cancelKey);
        }
        Assert.areEqual(200, first.statusCode, 'The first click works');
        Datetime cancelledOn = reread(ava.assignment.Id).PW_Cancelled_On__c;
        Assert.areEqual(400, again.statusCode, 'HTTP 400');
        Assert.areEqual(LINK_USED, PW_RestTestSupport.labelOf(again), 'Already used');
        Assert.areEqual(cancelledOn, reread(ava.assignment.Id).PW_Cancelled_On__c, 'Nothing else changed');
    }

    @IsTest
    static void aMadeUpOrExpiredKeyChangesNothing() {
        Reminder ava = reminder('Confirmed');
        String live = PW_MessagingPreferencesService.oneClickKey(ava.secret, 'Cancel');
        String forged = (live.left(1) == 'A' ? 'B' : 'A') + live.substring(1);
        List<RestResponse> responses = new List<RestResponse>();
        System.runAs(visitor()) {
            responses.add(click(PW_Digest.randomHex().left(64)));
            responses.add(click(forged));
            responses.add(click(''));
        }
        for (RestResponse response : responses) {
            Assert.areEqual(400, response.statusCode, 'HTTP 400');
            Assert.areEqual(LINK_USED, PW_RestTestSupport.labelOf(response), 'Not a live link');
        }
        Assert.areEqual('Confirmed', reread(ava.assignment.Id).PW_Status__c, 'No Assignment changed');
        Assert.isTrue(
            [SELECT PW_Email_Opt_In__c FROM Contact WHERE Id = :ava.person.Id].PW_Email_Opt_In__c,
            'No Contact changed'
        );
    }

    @IsTest
    static void oneClickIsRateLimitedPerNetwork() {
        RestResponse last;
        Integer tries = 0;
        System.runAs(visitor()) {
            Test.startTest();
            do {
                last = click(PW_Digest.randomUrlValue() + '.x');
                tries++;
            } while (last.statusCode != 429 && tries < MOST_TRIES);
            Test.stopTest();
        }
        Assert.areEqual(429, last.statusCode, 'Past the limit: HTTP 429 within ' + MOST_TRIES + ' tries');
        Assert.areEqual(RATE_LIMITED, PW_RestTestSupport.labelOf(last), 'Too many tries');
    }

    // --- renderCalendarFeed -------------------------------------------------------------------------

    @IsTest
    static void theIcsTextOfOneVolunteersUpcomingShifts() {
        List<Contact> people = PW_TestDataFactoryPeople.contact().insertMany(2);
        Contact ava = people[0];
        PW_Shift__c saturday = PW_TestDataFactoryScheduling.shift().put('Name', 'Saturday Sort').insertOne();
        PW_Shift__c other = PW_TestDataFactoryScheduling.shift().put('Name', 'Dropped Shift').insertOne();
        PW_Shift__c bens = PW_TestDataFactoryScheduling.shift().put('Name', 'Ben Shift').insertOne();
        PW_TestDataFactoryScheduling.assignment()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        PW_Assignment__c.PW_Contact__c => ava.Id,
                        PW_Assignment__c.PW_Shift__c => saturday.Id,
                        PW_Assignment__c.PW_Status__c => 'Confirmed'
                    },
                    new Map<SObjectField, Object>{
                        PW_Assignment__c.PW_Contact__c => ava.Id,
                        PW_Assignment__c.PW_Shift__c => other.Id,
                        PW_Assignment__c.PW_Status__c => 'Cancelled'
                    },
                    new Map<SObjectField, Object>{
                        PW_Assignment__c.PW_Contact__c => people[1].Id,
                        PW_Assignment__c.PW_Shift__c => bens.Id,
                        PW_Assignment__c.PW_Status__c => 'Confirmed'
                    }
                }
            );
        String session = PW_Digest.randomUrlValue();
        PW_TestDataFactory.createPortalSessions(
            new List<Map<SObjectField, Object>>{
                new Map<SObjectField, Object>{
                    PW_Portal_Session__c.PW_Contact__c => ava.Id,
                    PW_Portal_Session__c.PW_Session_Digest__c => PW_Digest.sha256Hex(session),
                    PW_Portal_Session__c.PW_Mode__c => PW_Identity.MODE_MAGIC_LINK
                }
            }
        );
        RestResponse response;
        System.runAs(visitor()) {
            String feedUrl = PW_MessagingServices.preferences()
                .getMyCalendarFeed(PW_IdentityResolver.resolve(session))
                .feedUrl;
            response = feed(feedUrl.substringAfterLast('/'));
        }
        Assert.areEqual(200, response.statusCode, 'The feed is served');
        String ics = response.responseBody.toString();
        Assert.isTrue(ics.startsWith('BEGIN:VCALENDAR'), 'ICS text');
        Assert.areEqual(1, ics.countMatches('BEGIN:VEVENT'), 'One event');
        Assert.isTrue(ics.contains('Saturday Sort'), 'For Saturday Sort');
        Assert.isTrue(ics.contains('DTSTART') && ics.contains('DTEND'), 'With its start and end');
        Assert.isFalse(ics.contains('Ben Shift'), 'Nothing about Ben');
        Assert.isFalse(ics.contains('Dropped Shift'), 'Nothing about the cancelled shift');
    }

    @IsTest
    static void anUnknownFeedKeyIsNotFound() {
        RestResponse response;
        System.runAs(visitor()) {
            response = feed(PW_Digest.randomUrlValue());
        }
        Assert.areEqual(404, response.statusCode, 'HTTP 404');
        Assert.areEqual(NOT_FOUND, PW_RestTestSupport.labelOf(response), 'Not found');
    }
}
