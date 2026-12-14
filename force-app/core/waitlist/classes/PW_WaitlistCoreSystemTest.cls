/**
 * Tests the waitlist's system-mode record access and getMyWaitlistPlace, the portal read built on
 * it (card WTL-001): each read is filtered by the Ids it is given, one query serves 200 records, and
 * a volunteer learns only their own place in line.
 */
@IsTest(testFor='ApexClass:PW_WaitlistCoreSystem, ApexClass:PW_WaitlistCoreService')
private class PW_WaitlistCoreSystemTest {
    private static User admin() {
        return new User(Id = UserInfo.getUserId());
    }

    private static List<PW_Assignment__c> bookings(List<PW_Shift__c> shifts, List<Contact> people, String status) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Integer i = 0; i < people.size(); i++) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Assignment__c.PW_Shift__c => shifts[Math.mod(i, shifts.size())].Id,
                    PW_Assignment__c.PW_Contact__c => people[i].Id,
                    PW_Assignment__c.PW_Status__c => status,
                    PW_Assignment__c.PW_Waitlist_Position__c => i + 1
                }
            );
        }
        return PW_TestDataFactoryScheduling.assignment().insertRows(rows);
    }

    private static String placeRefusal(PW_Identity identity, Id shiftId) {
        try {
            new PW_WaitlistCoreService().getMyWaitlistPlace(identity, shiftId);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    private static Integer guestCall(String body) {
        RestContext.request = new RestRequest();
        RestContext.request.requestURI = '/services/apexrest/portwood/v1/waitlist/getMyWaitlistPlace';
        RestContext.request.requestBody = Blob.valueOf(body);
        RestContext.response = new RestResponse();
        PW_GuestWaitlistResource.handle();
        return RestContext.response.statusCode;
    }

    @IsTest
    static void readsLinesForManyShiftsInOneQuery() {
        System.runAs(admin()) {
            List<PW_Shift__c> shifts = PW_TestDataFactoryScheduling.shift().insertMany(200);
            bookings(shifts, PW_TestDataFactory.createContacts(200), 'Waitlisted');
            Set<Id> shiftIds = new Map<Id, PW_Shift__c>(shifts).keySet();
            Test.startTest();
            List<PW_Shift__c> found = PW_WaitlistCoreSystem.shiftsById(shiftIds);
            List<PW_Assignment__c> lines = PW_WaitlistCoreSystem.linesFor(shiftIds);
            Assert.areEqual(2, Limits.getQueries(), 'One query each');
            Test.stopTest();
            Assert.areEqual(200, found.size(), 'All 200 shifts');
            Assert.areEqual(200, lines.size(), 'All 200 in line');
        }
    }

    @IsTest
    static void findsBookingsThatTouchTheTimeRange() {
        System.runAs(admin()) {
            PW_Shift__c food = PW_TestDataFactoryScheduling.shift().insertOne();
            PW_Shift__c later = PW_TestDataFactoryScheduling.shift()
                .withStart(food.PW_End__c.addDays(2))
                .withEnd(food.PW_End__c.addDays(3))
                .insertOne();
            List<Contact> people = PW_TestDataFactory.createContacts(2);
            bookings(new List<PW_Shift__c>{ food, later }, people, 'Confirmed');
            Set<Id> contactIds = new Map<Id, Contact>(people).keySet();
            List<PW_Assignment__c> found = PW_WaitlistCoreSystem.bookingsBetween(
                contactIds,
                food.PW_Start__c,
                food.PW_End__c
            );
            Assert.areEqual(1, found.size(), 'Only the booking at that time');
            Assert.areEqual(people[0].Id, found[0].PW_Contact__c, 'The person booked then');
        }
    }

    @IsTest
    static void remembersWhoWasToldTheyWereSkipped() {
        System.runAs(admin()) {
            PW_Shift__c food = PW_TestDataFactoryScheduling.shift().insertOne();
            List<PW_Assignment__c> rows = bookings(
                new List<PW_Shift__c>{ food },
                PW_TestDataFactory.createContacts(2),
                'Waitlisted'
            );
            PW_TestDataFactoryEngagement.message()
                .put('PW_Related_Record_Id__c', String.valueOf(rows[0].Id))
                .put('PW_Template_Name__c', PW_WaitlistCoreService.SKIPPED_TEMPLATE)
                .insertOne();
            Set<String> asked = new Set<String>{ String.valueOf(rows[0].Id), String.valueOf(rows[1].Id) };
            Assert.areEqual(
                new Set<String>{ String.valueOf(rows[0].Id) },
                PW_WaitlistCoreSystem.alreadyToldSkipped(asked),
                'Only Ana was told'
            );
            PW_WaitlistCoreSystem.saveAssignments(
                new List<PW_Assignment__c>{ new PW_Assignment__c(Id = rows[0].Id, PW_Waitlist_Position__c = 7) }
            );
            Assert.areEqual(
                7,
                PW_WaitlistCoreSystem.linesFor(new Set<Id>{ food.Id })[1].PW_Waitlist_Position__c,
                'The change is saved'
            );
        }
    }

    @IsTest
    static void tellsTheSignedInPersonTheirPlace() {
        System.runAs(admin()) {
            PW_Shift__c food = PW_TestDataFactoryScheduling.shift().insertOne();
            List<Contact> people = PW_TestDataFactory.createContacts(3);
            List<PW_Assignment__c> rows = bookings(new List<PW_Shift__c>{ food }, people, 'Waitlisted');
            PW_WaitlistCoreService waitlist = new PW_WaitlistCoreService();
            Test.startTest();
            PW_MyWaitlistPlaceDto place = waitlist.getMyWaitlistPlace(
                new PW_Identity(people[2].Id, PW_Identity.MODE_MAGIC_LINK, null),
                food.Id
            );
            Assert.isTrue(Limits.getQueries() <= 2, 'Within 2 SOQL');
            Test.stopTest();
            Assert.areEqual(rows[2].Id, place.assignmentId, 'Ana\'s own Assignment');
            Assert.areEqual(food.Id, place.shiftId, 'The shift asked about');
            Assert.areEqual(3, place.position, 'Third in line');
            Assert.areEqual(2, place.aheadOfYou, 'Two ahead');
        }
    }

    @IsTest
    static void neverTellsAboutSomeoneElsesPlace() {
        System.runAs(admin()) {
            PW_Shift__c food = PW_TestDataFactoryScheduling.shift().insertOne();
            bookings(new List<PW_Shift__c>{ food }, PW_TestDataFactory.createContacts(1), 'Waitlisted');
            Id ana = PW_TestDataFactory.createContacts(1)[0].Id;
            PW_Identity signedIn = new PW_Identity(ana, PW_Identity.MODE_MAGIC_LINK, null);
            Assert.areEqual('PW_Error_Wtl_Not_Waitlisted', placeRefusal(signedIn, food.Id), 'Ana is not in line');
            Assert.areEqual('PW_Error_Wtl_Not_Waitlisted', placeRefusal(signedIn, null), 'No shift');
            Assert.areEqual('PW_Error_Not_Authorized', placeRefusal(null, food.Id), 'No identity');
            Assert.areEqual(
                'PW_Error_Not_Authorized',
                placeRefusal(new PW_Identity(ana, PW_Identity.MODE_KIOSK, null), food.Id),
                'A kiosk session lacks self'
            );
        }
    }

    @IsTest
    static void guestEndpointAnswersOnlyForAValidSession() {
        System.runAs(admin()) {
            PW_Shift__c food = PW_TestDataFactoryScheduling.shift().insertOne();
            List<Contact> people = PW_TestDataFactory.createContacts(2);
            bookings(new List<PW_Shift__c>{ food }, people, 'Waitlisted');
            String sessionValue = PW_Digest.randomUrlValue();
            PW_TestDataFactory.createPortalSessions(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        PW_Portal_Session__c.PW_Contact__c => people[1].Id,
                        PW_Portal_Session__c.PW_Session_Digest__c => PW_Digest.sha256Hex(sessionValue)
                    }
                }
            );
            String shift = '"shiftId":"' + food.Id + '"';
            Assert.areEqual(
                200,
                guestCall('{"session":"' + sessionValue + '",' + shift + '}'),
                'A valid session gets an answer'
            );
            String answer = RestContext.response.responseBody.toString();
            Assert.isTrue(answer.contains('"aheadOfYou":1'), 'Ben has one person ahead');
            Assert.isFalse(answer.contains(String.valueOf(people[0].Id)), 'Nothing about the person ahead');
            Assert.areEqual(
                401,
                guestCall('{"session":"' + PW_Digest.randomUrlValue() + '",' + shift + '}'),
                'A forged session is refused'
            );
            Assert.areEqual(401, guestCall('{' + shift + '}'), 'No session is refused');
            Assert.areEqual(
                400,
                guestCall('{"session":"' + sessionValue + '",' + shift + ',"contactId":"' + people[0].Id + '"}'),
                'An extra field is refused'
            );
        }
    }
}
