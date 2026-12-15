/**
 * Red team tests for the private calendar feed (RT-46, RT-47 in docs/security/m0-red-team.md, A47).
 * They attack GET /services/apexrest/portwood/v1/calendar/<key>.ics the way a stranger, a former
 * volunteer, or another volunteer would: with no session, from the outside, through
 * PW_GuestCalendarFeedResource. The only thing a test takes from the service is the link a
 * volunteer gets from newMyCalendarFeed, as the portal shows it.
 *
 * Each rt method asserts the safe behavior. Records come from PW_TestDataFactory.
 */
@IsTest(testFor='ApexClass:PW_GuestCalendarFeedResource, ApexClass:PW_MessagingPreferencesFeed')
private class PW_RedTeamCalendarFeedTest {
    private static final String FEED_ROOT = '/portwood/v1/calendar/';
    private static final String NETWORK_A = '203.0.113.10';
    private static final String NETWORK_B = '198.51.100.20';
    private static final Set<String> ICS_PROPERTIES = new Set<String>{
        'BEGIN',
        'END',
        'VERSION',
        'PRODID',
        'CALSCALE',
        'METHOD',
        'UID',
        'DTSTAMP',
        'DTSTART',
        'DTEND',
        'SUMMARY',
        'LOCATION'
    };

    private static User adminUser;

    // A54: a factory user who holds PW_Admin, never the org's own user.
    private static User admin() {
        if (adminUser == null) {
            adminUser = PW_TestDataFactory.user().withPermissionSetGroup('PW_Admin').insertOne();
        }
        return adminUser;
    }

    // A user with no object access, standing in for the site guest user.
    private static User stranger() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
    }

    private static Contact person(String lastName, String status) {
        return PW_TestDataFactory.contact()
            .withVolunteerStatus(status)
            .withEmail(lastName.toLowerCase() + '@example.org')
            .put('LastName', lastName)
            .put('Phone', '555-0100')
            .insertOne();
    }

    private static PW_Shift__c upcomingShift(String name) {
        return PW_TestDataFactoryScheduling.shift()
            .withStart(Datetime.now().addDays(3))
            .withEnd(Datetime.now().addDays(3).addHours(3))
            .withStatus('Open')
            .put('Name', name)
            .put('PW_Notes__c', 'Secret door code 4711')
            .insertOne();
    }

    private static PW_Assignment__c book(Id contactId, Id shiftId) {
        return PW_TestDataFactoryScheduling.assignment()
            .withContact(contactId)
            .withShift(shiftId)
            .withStatus('Confirmed')
            .insertOne();
    }

    /**
     * The volunteer asks the portal for a new link; answers the last part of its address.
     * @param contactId the signed-in volunteer
     * @return the key with its .ics ending, as a calendar app would request it
     */
    private static String newLink(Id contactId) {
        return PW_MessagingServices.preferences()
            .newMyCalendarFeed(new PW_Identity(contactId, PW_Identity.MODE_MAGIC_LINK, null))
            .feedPath.substringAfter(PW_MessagingPreferencesService.FEED_PATH);
    }

    private static void turnOff(Id contactId) {
        PW_MessagingServices.preferences()
            .turnOffMyCalendarFeed(new PW_Identity(contactId, PW_Identity.MODE_MAGIC_LINK, null));
    }

    /**
     * Requests a feed the way a calendar app does: a GET with no session and no body.
     * @param tail everything after /portwood/v1/calendar/
     * @param network the caller's IP address
     * @return the response
     */
    private static RestResponse fetch(String tail, String network) {
        RestRequest request = new RestRequest();
        request.httpMethod = 'GET';
        request.requestURI = FEED_ROOT + tail;
        request.remoteAddress = network;
        RestContext.request = request;
        RestContext.response = new RestResponse();
        PW_GuestCalendarFeedResource.feed();
        return RestContext.response;
    }

    private static String body(RestResponse response) {
        return response.responseBody == null ? '' : response.responseBody.toString();
    }

    private static void assertNotFound(RestResponse response, String why) {
        Assert.areEqual(404, response.statusCode, why);
        Map<String, Object> answer = (Map<String, Object>) JSON.deserializeUntyped(body(response));
        Assert.areEqual(
            new Set<String>{ 'labelKey', 'message' },
            answer.keySet(),
            'A 404 holds only its label: ' + why
        );
        Assert.areEqual('PW_Error_Not_Found', answer.get('labelKey'), why);
        Assert.areEqual('no-store', response.headers.get('Cache-Control'), 'Nothing is cached: ' + why);
    }

    @IsTest
    static void rt46aGuessedKeysAnswerNotFoundAndHitTheNetworkLimit() {
        Contact ava;
        System.runAs(admin()) {
            ava = person('Reed', 'Active');
        }
        List<Integer> statuses = new List<Integer>();
        Integer realKeyFromGuesser;
        Integer realKeyFromElsewhere;
        System.runAs(stranger()) {
            String link = newLink(ava.Id);
            Test.startTest();
            for (Integer i = 0; i <= PW_MessagingPreferencesService.FEED_MISSES_PER_NETWORK; i++) {
                statuses.add(fetch(PW_Digest.randomUrlValue() + '.ics', NETWORK_A).statusCode);
            }
            realKeyFromGuesser = fetch(link, NETWORK_A).statusCode;
            realKeyFromElsewhere = fetch(link, NETWORK_B).statusCode;
            Test.stopTest();
        }
        for (Integer i = 0; i < PW_MessagingPreferencesService.FEED_MISSES_PER_NETWORK; i++) {
            Assert.areEqual(404, statuses[i], 'Guess ' + (i + 1) + ' of a well-formed random key is not found');
        }
        Assert.areEqual(429, statuses[statuses.size() - 1], 'The 21st miss in an hour from one network is refused');
        Assert.areEqual(429, realKeyFromGuesser, 'A network over the miss limit is refused even with a real key');
        Assert.areEqual(200, realKeyFromElsewhere, 'Another network still gets the real feed');
    }

    @IsTest
    static void rt46bAKeyOfTheWrongShapeLooksNobodyUpButStillCounts() {
        Integer wrongShapeQueries;
        Integer rightShapeQueries;
        RestResponse wrongShape;
        System.runAs(stranger()) {
            Test.startTest();
            Integer before = Limits.getQueries();
            wrongShape = fetch(PW_Digest.randomHex() + '.ics', NETWORK_A);
            wrongShapeQueries = Limits.getQueries() - before;
            before = Limits.getQueries();
            fetch(PW_Digest.randomUrlValue() + '.ics', NETWORK_A);
            rightShapeQueries = Limits.getQueries() - before;
            Test.stopTest();
        }
        assertNotFound(wrongShape, 'A 64-character hex key is the wrong shape');
        Assert.areEqual(1, wrongShapeQueries, 'A wrong-shape key reads only its rate bucket, never a Contact');
        Assert.areEqual(2, rightShapeQueries, 'A well-formed unknown key reads one Contact lookup and the bucket');
    }

    @IsTest
    static void rt46cAnOldKeyStopsTheMomentANewLinkIsMade() {
        Contact ava;
        System.runAs(admin()) {
            ava = person('Reed', 'Active');
        }
        RestResponse oldKey;
        RestResponse newKey;
        System.runAs(stranger()) {
            String first = newLink(ava.Id);
            String second = newLink(ava.Id);
            Assert.areNotEqual(first, second, 'A new link has a new key');
            Test.startTest();
            oldKey = fetch(first, NETWORK_A);
            newKey = fetch(second, NETWORK_A);
            Test.stopTest();
        }
        assertNotFound(oldKey, 'The replaced link');
        Assert.areEqual(200, newKey.statusCode, 'The new link works');
    }

    @IsTest
    static void rt46dAKeyStopsWhenTheFeedIsTurnedOff() {
        Contact ava;
        System.runAs(admin()) {
            ava = person('Reed', 'Active');
        }
        RestResponse afterOff;
        Contact saved;
        System.runAs(stranger()) {
            String link = newLink(ava.Id);
            Assert.areEqual(200, fetch(link, NETWORK_A).statusCode, 'The link works before it is turned off');
            turnOff(ava.Id);
            Test.startTest();
            afterOff = fetch(link, NETWORK_A);
            Test.stopTest();
        }
        assertNotFound(afterOff, 'A turned-off link');
        saved = [
            SELECT PW_Calendar_Feed_Digest__c, PW_Calendar_Feed_Made_On__c
            FROM Contact
            WHERE Id = :ava.Id
            WITH SYSTEM_MODE
        ];
        Assert.isNull(saved.PW_Calendar_Feed_Digest__c, 'Turning off clears the digest');
        Assert.isNull(saved.PW_Calendar_Feed_Made_On__c, 'Turning off clears the day');
    }

    @IsTest
    static void rt46eOneVolunteersKeyNeverShowsAnothersShifts() {
        Contact ava;
        Contact ben;
        PW_Assignment__c avas;
        PW_Assignment__c bens;
        System.runAs(admin()) {
            ava = person('Reed', 'Active');
            ben = person('Ortiz', 'Active');
            avas = book(ava.Id, upcomingShift('Ava Pantry Shift').Id);
            bens = book(ben.Id, upcomingShift('Ben Warehouse Shift').Id);
        }
        String avaLink;
        System.runAs(stranger()) {
            avaLink = newLink(ava.Id);
            newLink(ben.Id);
        }
        // What a staff export or a leaked backup would show: the stored digest, never the key.
        String benDigest = [SELECT PW_Calendar_Feed_Digest__c FROM Contact WHERE Id = :ben.Id WITH SYSTEM_MODE]
        .PW_Calendar_Feed_Digest__c;
        String avaFeed;
        RestResponse digestAsKey;
        System.runAs(stranger()) {
            Test.startTest();
            avaFeed = body(fetch(avaLink, NETWORK_A));
            digestAsKey = fetch(benDigest + '.ics', NETWORK_A);
            Test.stopTest();
        }
        Assert.areEqual(1, avaFeed.countMatches('BEGIN:VEVENT'), 'Ava sees one shift');
        Assert.isTrue(avaFeed.contains('Ava Pantry Shift'), 'Ava sees her own shift');
        Assert.isTrue(avaFeed.contains('UID:' + avas.Id), 'The event is her Assignment');
        Assert.isFalse(avaFeed.contains('Ben Warehouse Shift'), 'Ava never sees Ben\'s shift');
        Assert.isFalse(avaFeed.contains(String.valueOf(bens.Id)), 'Ava never sees Ben\'s Assignment');
        Assert.isFalse(avaFeed.contains('Ortiz'), 'Ava never sees Ben\'s name');
        assertNotFound(digestAsKey, 'A stored digest (as a staff export would show it) is not a key');
    }

    @IsTest
    static void rt46fInactiveAndDoNotPlaceVolunteersGetNoFeed() {
        Map<String, Contact> byStatus = new Map<String, Contact>();
        System.runAs(admin()) {
            for (String status : new List<String>{ 'Inactive', 'Do Not Place', 'Active' }) {
                Contact someone = person('Status' + status.deleteWhitespace(), status);
                book(someone.Id, upcomingShift('Shift for ' + status).Id);
                byStatus.put(status, someone);
            }
        }
        Map<String, RestResponse> answers = new Map<String, RestResponse>();
        System.runAs(stranger()) {
            Map<String, String> links = new Map<String, String>();
            for (String status : byStatus.keySet()) {
                links.put(status, newLink(byStatus.get(status).Id));
            }
            Test.startTest();
            for (String status : links.keySet()) {
                answers.put(status, fetch(links.get(status), NETWORK_A));
            }
            Test.stopTest();
        }
        assertNotFound(answers.get('Inactive'), 'An Inactive volunteer');
        assertNotFound(answers.get('Do Not Place'), 'A Do Not Place volunteer');
        Assert.areEqual(200, answers.get('Active').statusCode, 'An Active volunteer gets the feed');
    }

    @IsTest
    static void rt47MalformedOversizedAndTraversingKeysAnswerNotFound() {
        Contact ava;
        System.runAs(admin()) {
            ava = person('Reed', 'Active');
        }
        Map<String, RestResponse> answers = new Map<String, RestResponse>();
        RestResponse upperCaseEnding;
        System.runAs(stranger()) {
            String link = newLink(ava.Id);
            String key = link.removeEnd('.ics');
            Map<String, String> attacks = new Map<String, String>{
                'empty' => '',
                'only the ending' => '.ics',
                'oversized' => key +
                key +
                key +
                '.ics',
                'one character short' => key.left(42) + '.ics',
                'one character long' => key + 'A.ics',
                'padding' => key.left(42) + '=.ics',
                'standard base64 characters' => key.left(41) + '+/.ics',
                'double ending' => link + '.ics',
                'quote and SOQL' => '\' OR Id != null OR Name = \'',
                'percent-encoded slash' => '..%2F..%2F' + link,
                'traversal before' => '../calendar/' + link,
                'extra segment before' => 'junk/' + link,
                'extra segment after' => link + '/extra',
                'trailing slash' => key + '/',
                'whitespace' => ' ' +
                key +
                ' .ics',
                'non-ASCII' => key.left(42) + 'é.ics',
                'Contact Id' => ava.Id + '.ics'
            };
            Test.startTest();
            Integer i = 0;
            for (String attack : attacks.keySet()) {
                // A fresh network per attack, so the miss limit never hides the answer.
                answers.put(attack, fetch(attacks.get(attack), '192.0.2.' + (i++)));
            }
            upperCaseEnding = fetch(key + '.ICS', '192.0.2.200');
            Test.stopTest();
        }
        for (String attack : answers.keySet()) {
            assertNotFound(answers.get(attack), attack);
            Assert.isFalse(body(answers.get(attack)).contains('Exception'), 'No technical detail: ' + attack);
        }
        Assert.areEqual(200, upperCaseEnding.statusCode, 'The ending is not case sensitive, the key is');
    }

    @IsTest
    static void rt46gTheFeedHoldsOnlyShiftTimesNamesAndPlaces() {
        Contact ava;
        PW_Shift__c shift;
        System.runAs(admin()) {
            ava = person('Reedsecret', 'Active');
            shift = upcomingShift('Pantry Sort');
            book(ava.Id, shift.Id);
            shift = [SELECT PW_Check_In_Ref__c FROM PW_Shift__c WHERE Id = :shift.Id WITH SYSTEM_MODE];
        }
        String link;
        RestResponse response;
        System.runAs(stranger()) {
            link = newLink(ava.Id);
            Test.startTest();
            response = fetch(link, NETWORK_A);
            Test.stopTest();
        }
        String ics = body(response);
        Assert.areEqual(200, response.statusCode, 'The feed is served');
        Assert.areEqual('text/calendar; charset=utf-8', response.headers.get('Content-Type'), 'The feed is a calendar');
        Assert.areEqual('no-store', response.headers.get('Cache-Control'), 'The feed is never cached');
        for (String line : ics.split('\r\n')) {
            Assert.isTrue(ICS_PROPERTIES.contains(line.substringBefore(':')), 'Only allowed properties: ' + line);
        }
        String digest = PW_Digest.sha256Hex(link.removeEnd('.ics'));
        for (
            String secret : new List<String>{
                'Reedsecret',
                'reedsecret@example.org',
                '555-0100',
                String.valueOf(ava.Id),
                'Secret door code',
                shift.PW_Check_In_Ref__c,
                link.removeEnd('.ics'),
                digest
            }
        ) {
            Assert.isFalse(
                String.isNotBlank(secret) && ics.containsIgnoreCase(secret),
                'The feed never holds ' + secret
            );
        }
        Assert.isTrue(ics.contains('SUMMARY:Pantry Sort'), 'The shift name is there');
    }

    @IsTest
    static void rt46hTheResourceReachesNoOtherObject() {
        Contact ava;
        PW_Shift__c shift;
        PW_Assignment__c booking;
        System.runAs(admin()) {
            ava = person('Reed', 'Active');
            shift = upcomingShift('Pantry Sort');
            booking = book(ava.Id, shift.Id);
        }
        List<RestResponse> answers = new List<RestResponse>();
        Boolean strangerCanReadContacts;
        System.runAs(stranger()) {
            newLink(ava.Id);
            strangerCanReadContacts = Schema.SObjectType.Contact.isAccessible();
            Test.startTest();
            Integer i = 0;
            for (
                String tail : new List<String>{
                    shift.Id + '.ics',
                    booking.Id + '.ics',
                    'Contact/' + ava.Id,
                    '?q=SELECT+Id+FROM+Contact',
                    '../messaging/getMyPreferences',
                    '../../sobjects/Contact/' + ava.Id
                }
            ) {
                answers.add(fetch(tail, '192.0.2.' + (i++)));
            }
            Test.stopTest();
        }
        for (RestResponse response : answers) {
            assertNotFound(response, 'Any other record or path');
            Assert.isFalse(body(response).contains('Reed'), 'No record data in a refusal');
        }
        Assert.isFalse(strangerCanReadContacts, 'The guest-like user has no Contact access of its own');
    }

    @IsTest
    static void rt46iTwoHundredShiftsStayWithinHeapCpuAndQueryLimits() {
        Contact ava;
        System.runAs(admin()) {
            ava = person('Reed', 'Active');
            List<Map<Schema.SObjectField, Object>> shiftRows = new List<Map<Schema.SObjectField, Object>>();
            for (Integer i = 0; i < 200; i++) {
                shiftRows.add(
                    new Map<Schema.SObjectField, Object>{
                        PW_Shift__c.Name => 'Bulk Shift ' + i,
                        PW_Shift__c.PW_Start__c => Datetime.now().addDays(1).addHours(i),
                        PW_Shift__c.PW_End__c => Datetime.now().addDays(1).addHours(i + 1),
                        PW_Shift__c.PW_Status__c => 'Open'
                    }
                );
            }
            List<Map<Schema.SObjectField, Object>> bookingRows = new List<Map<Schema.SObjectField, Object>>();
            for (PW_Shift__c shift : PW_TestDataFactoryScheduling.shift().insertRows(shiftRows)) {
                bookingRows.add(
                    new Map<Schema.SObjectField, Object>{
                        PW_Assignment__c.PW_Contact__c => ava.Id,
                        PW_Assignment__c.PW_Shift__c => shift.Id,
                        PW_Assignment__c.PW_Status__c => 'Confirmed'
                    }
                );
            }
            PW_TestDataFactoryScheduling.assignment().insertRows(bookingRows);
        }
        RestResponse response;
        Integer cpu;
        Integer heap;
        Integer queries;
        Integer dml;
        System.runAs(stranger()) {
            String link = newLink(ava.Id);
            Test.startTest();
            Integer cpuBefore = Limits.getCpuTime();
            Integer heapBefore = Limits.getHeapSize();
            response = fetch(link, NETWORK_A);
            cpu = Limits.getCpuTime() - cpuBefore;
            heap = Limits.getHeapSize() - heapBefore;
            queries = Limits.getQueries();
            dml = Limits.getDmlStatements();
            Test.stopTest();
        }
        Assert.areEqual(200, response.statusCode, 'The feed is served');
        Assert.areEqual(200, body(response).countMatches('BEGIN:VEVENT'), 'All 200 shifts are listed');
        Assert.isTrue(cpu < 1500, 'The feed stays within its 1500 ms CPU budget: ' + cpu);
        Assert.isTrue(heap < 1000000, 'The feed stays well under the heap limit: ' + heap);
        Assert.isTrue(queries <= 4, 'The feed stays within its 4 SOQL budget: ' + queries);
        Assert.isTrue(dml <= 1, 'The feed stays within its 1 DML budget: ' + dml);
    }
}
