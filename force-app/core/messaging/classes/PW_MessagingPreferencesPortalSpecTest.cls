// MSG-003 tests written apart from the code, from score/contracts/messaging.yaml and the @card:MSG-003
// @guest scenarios in score/acceptance/msg.feature as they stand on m0/slice-plan: getMyPreferences,
// saveMyPreferences, and getMyCalendarFeed, called through PW_GuestMessagingResource.
@IsTest(testFor='ApexClass:PW_MessagingPreferencesService, ApexClass:PW_MessagingPreferencesSystem')
private class PW_MessagingPreferencesPortalSpecTest {
    private static final String NOT_AUTHORIZED = 'PW_Error_Not_Authorized';
    private static final String VALIDATION = 'PW_Error_Validation';
    private static final Integer MANY = 200;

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

    private static Map<String, Object> answer(RestResponse response) {
        return (Map<String, Object>) JSON.deserializeUntyped(response.responseBody.toString());
    }

    private static Contact volunteer(String language) {
        return PW_TestDataFactoryPeople.contact()
            .put('PW_Email_Opt_In__c', true)
            .put('PW_Preferred_Language__c', language)
            .insertOne();
    }

    private static Map<String, Object> preferences() {
        return new Map<String, Object>{
            'emailOptIn' => false,
            'remindersOn' => true,
            'preferredChannel' => 'Email',
            'preferredLanguage' => 'es',
            'quietHoursStart' => 22,
            'quietHoursEnd' => 7,
            'reminderLeadHours' => 24
        };
    }

    // The calendar digest is a secret no Portwood set can read, so the test reads it in system mode.
    private static Contact reread(Id contactId) {
        return [
            SELECT
                PW_Email_Opt_In__c,
                PW_Preferred_Language__c,
                PW_Preferred_Channel__c,
                PW_Quiet_Start_Hour__c,
                PW_Quiet_End_Hour__c,
                PW_Reminder_Lead_Hours__c,
                PW_Calendar_Feed_Digest__c
            FROM Contact
            WHERE Id = :contactId
            WITH SYSTEM_MODE
        ];
    }

    // --- getMyPreferences ---------------------------------------------------------------------------

    @IsTest
    static void theSignedInVolunteersPreferences() {
        Contact ava = volunteer('es');
        String session = signIn(ava.Id, PW_Identity.MODE_MAGIC_LINK);
        RestResponse response;
        System.runAs(visitor()) {
            response = call('getMyPreferences', new Map<String, Object>{ 'session' => session });
        }
        Assert.areEqual(200, response.statusCode, 'Ava gets her preferences');
        Map<String, Object> mine = answer(response);
        Assert.areEqual(true, mine.get('emailOptIn'), 'emailOptIn');
        Assert.areEqual('es', mine.get('preferredLanguage'), 'preferredLanguage');
    }

    @IsTest
    static void getMyPreferencesStaysInBudgetWithTwoHundredOthers() {
        List<Map<SObjectField, Object>> others = new List<Map<SObjectField, Object>>();
        for (Integer index = 0; index < MANY; index++) {
            others.add(
                new Map<SObjectField, Object>{
                    Contact.PW_Email_Opt_In__c => false,
                    Contact.PW_Preferred_Language__c => 'en_US'
                }
            );
        }
        PW_TestDataFactory.createContacts(others);
        Contact ava = volunteer('es');
        String session = signIn(ava.Id, PW_Identity.MODE_MAGIC_LINK);
        PW_Identity identity = PW_IdentityResolver.resolve(session);
        PW_NotificationPreferencesDto mine;
        Integer queries;
        Integer saves;
        Integer cpu;
        System.runAs(visitor()) {
            Test.startTest();
            Integer started = Limits.getCpuTime();
            mine = PW_MessagingServices.preferences().getMyPreferences(identity);
            cpu = Limits.getCpuTime() - started;
            queries = Limits.getQueries();
            saves = Limits.getDmlStatements();
            Test.stopTest();
        }
        Assert.areEqual('es', mine.preferredLanguage, 'Only Ava\'s preferences');
        Assert.isTrue(mine.emailOptIn, 'Ava\'s opt-in');
        Assert.isTrue(queries <= 1, 'getMyPreferences should stay within 1 SOQL query, used ' + queries);
        Assert.areEqual(0, saves, 'getMyPreferences writes nothing');
        Assert.isTrue(cpu <= 200, 'getMyPreferences should stay within 200 ms CPU, used ' + cpu);
    }

    // --- saveMyPreferences --------------------------------------------------------------------------

    @IsTest
    static void saveTheSignedInVolunteersPreferences() {
        Contact ava = volunteer('en_US');
        String session = signIn(ava.Id, PW_Identity.MODE_MAGIC_LINK);
        RestResponse response;
        System.runAs(visitor()) {
            response = call(
                'saveMyPreferences',
                new Map<String, Object>{ 'session' => session, 'preferences' => preferences() }
            );
        }
        Assert.areEqual(200, response.statusCode, 'Saved: ' + response.responseBody.toString());
        Assert.areEqual(false, answer(response).get('emailOptIn'), 'The answer is the saved preferences');
        Contact saved = reread(ava.Id);
        Assert.isFalse(saved.PW_Email_Opt_In__c, 'News Email Opt-In unchecked');
        Assert.areEqual('es', saved.PW_Preferred_Language__c, 'Preferred Language');
        Assert.areEqual(22, saved.PW_Quiet_Start_Hour__c, 'Quiet Hours Start');
        Assert.areEqual(7, saved.PW_Quiet_End_Hour__c, 'Quiet Hours End');
        Assert.areEqual(24, saved.PW_Reminder_Lead_Hours__c, 'First Reminder');
    }

    @IsTest
    static void saveMyPreferencesIsRefusedForBadAnswers() {
        Contact ava = volunteer('en_US');
        String session = signIn(ava.Id, PW_Identity.MODE_MAGIC_LINK);
        Map<String, Object> badAnswers = new Map<String, Object>{
            'preferredLanguage' => 'klingon',
            'preferredChannel' => 'Text Message',
            'quietHoursStart' => 25,
            'reminderLeadHours' => 0
        };
        Map<String, RestResponse> responses = new Map<String, RestResponse>();
        System.runAs(visitor()) {
            for (String field : badAnswers.keySet()) {
                Map<String, Object> bad = preferences();
                bad.put(field, badAnswers.get(field));
                responses.put(
                    field,
                    call('saveMyPreferences', new Map<String, Object>{ 'session' => session, 'preferences' => bad })
                );
            }
        }
        for (String field : responses.keySet()) {
            Assert.areEqual(400, responses.get(field).statusCode, field + ': HTTP 400');
            Assert.areEqual(VALIDATION, PW_RestTestSupport.labelOf(responses.get(field)), field + ': refused');
        }
        Contact saved = reread(ava.Id);
        Assert.isTrue(saved.PW_Email_Opt_In__c, 'Ava is unchanged');
        Assert.areEqual('en_US', saved.PW_Preferred_Language__c, 'Ava is unchanged');
    }

    @IsTest
    static void saveMyPreferencesChangesOnlyTheSignedInVolunteer() {
        Contact ava = volunteer('en_US');
        Contact ben = volunteer('en_US');
        String session = signIn(ava.Id, PW_Identity.MODE_MAGIC_LINK);
        RestResponse response;
        System.runAs(visitor()) {
            response = call(
                'saveMyPreferences',
                new Map<String, Object>{ 'session' => session, 'contactId' => ben.Id, 'preferences' => preferences() }
            );
        }
        Assert.isTrue(response.statusCode == 400 || response.statusCode == 401, 'HTTP 400 or 401');
        Assert.isTrue(reread(ben.Id).PW_Email_Opt_In__c, 'Ben still has News Email Opt-In checked');
    }

    // --- getMyCalendarFeed --------------------------------------------------------------------------

    @IsTest
    static void thePrivateCalendarLinkIsMadeOnFirstAsk() {
        Contact ava = volunteer('en_US');
        String session = signIn(ava.Id, PW_Identity.MODE_MAGIC_LINK);
        RestResponse first;
        RestResponse second;
        System.runAs(visitor()) {
            first = call('getMyCalendarFeed', new Map<String, Object>{ 'session' => session });
            second = call('getMyCalendarFeed', new Map<String, Object>{ 'session' => session });
        }
        Assert.areEqual(200, first.statusCode, 'First ask');
        Assert.areEqual(200, second.statusCode, 'Second ask');
        String feedUrl = (String) answer(first).get('feedUrl');
        Assert.areEqual(feedUrl, answer(second).get('feedUrl'), 'The same feedUrl both times');
        // Calendar apps get the key as a file name, so the link may end in .ics; the key is what comes before it.
        String feedKey = feedUrl.substringAfterLast('/').removeEndIgnoreCase('.ics');
        String digest = reread(ava.Id).PW_Calendar_Feed_Digest__c;
        Assert.areEqual(PW_Digest.sha256Hex(feedKey), digest, 'The Contact keeps the SHA-256 of the key');
        Assert.areNotEqual(feedKey, digest, 'Not the key itself');
    }

    // --- sessions -----------------------------------------------------------------------------------

    @IsTest
    static void refusesAMissingExpiredRevokedForgedOrKioskSession() {
        Contact ava = volunteer('en_US');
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
                responses.add(call('getMyPreferences', new Map<String, Object>{ 'session' => session }));
                responses.add(
                    call(
                        'saveMyPreferences',
                        new Map<String, Object>{ 'session' => session, 'preferences' => preferences() }
                    )
                );
                responses.add(call('getMyCalendarFeed', new Map<String, Object>{ 'session' => session }));
            }
            queries = Limits.getQueries();
            Test.stopTest();
        }
        Assert.areEqual(18, responses.size(), 'Three calls for each of six sessions');
        for (RestResponse response : responses) {
            Assert.areEqual(401, response.statusCode, 'HTTP 401');
            Assert.areEqual(NOT_AUTHORIZED, PW_RestTestSupport.labelOf(response), 'Not authorized');
        }
        Assert.isTrue(queries <= 18, 'At most the session lookup runs for each call, used ' + queries);
        Contact saved = reread(ava.Id);
        Assert.isTrue(saved.PW_Email_Opt_In__c, 'Ava is unchanged');
        Assert.isNull(saved.PW_Calendar_Feed_Digest__c, 'No calendar link is made');
    }
}
