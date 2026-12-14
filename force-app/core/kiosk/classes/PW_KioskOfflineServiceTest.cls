/**
 * Tests for PW_KioskOfflineService (KSK-003): a lead's and a kiosk's offline rosters, and replaying
 * offline check-ins once each, in time order, inside the caller's scope, with the 200-action bulk
 * case.
 */
@IsTest(testFor='ApexClass:PW_KioskOfflineService, ApexClass:PW_KioskOfflineSystem')
private class PW_KioskOfflineServiceTest {
    private static final String CHICAGO = 'America/Chicago';

    private static PW_IKioskOfflineService service() {
        return PW_KioskServices.offline();
    }

    private static User admin() {
        return new User(Id = UserInfo.getUserId());
    }

    private static Datetime todayNoonInChicago() {
        return PW_KioskOfflineService.dayOf(CHICAGO, Datetime.now())[0].addHours(12);
    }

    private static Contact person(String first, String last) {
        return PW_TestDataFactory.contact()
            .put('FirstName', first)
            .put('LastName', last)
            .put('PW_Emergency_Contact_Name__c', 'Al ' + last)
            .put('PW_Emergency_Contact_Phone__c', '555-0110')
            .insertOne();
    }

    private static PW_Shift__c shift(String name, Id locationId, Id leadId) {
        return shiftOn(new List<Object>{ name, locationId, leadId }, 0);
    }

    private static PW_Shift__c shiftOn(List<Object> nameLocationLead, Integer daysAhead) {
        String name = (String) nameLocationLead[0];
        Id locationId = (Id) nameLocationLead[1];
        Id leadId = (Id) nameLocationLead[2];
        Datetime starts = todayNoonInChicago().addDays(daysAhead);
        return PW_TestDataFactoryScheduling.shift()
            .put('Name', name)
            .put('PW_Location__c', locationId)
            .put('PW_Lead_Contact__c', leadId)
            .put('PW_Start__c', starts)
            .put('PW_End__c', starts.addHours(4))
            .insertOne();
    }

    private static PW_Assignment__c booking(Id shiftId, Id contactId) {
        return PW_TestDataFactoryScheduling.assignment()
            .withShift(shiftId)
            .withContact(contactId)
            .withStatus('Confirmed')
            .insertOne();
    }

    private static PW_Location__c place(String name) {
        return PW_TestDataFactoryPrograms.location().put('Name', name).put('PW_Time_Zone__c', CHICAGO).insertOne();
    }

    // An offline action: the assignment, what was done, and the device's ref; at the given time.
    private static PW_OfflineRosterActionDto action(List<Object> assignmentKindRef, Datetime at) {
        PW_OfflineRosterActionDto result = new PW_OfflineRosterActionDto();
        result.assignmentId = (Id) assignmentKindRef[0];
        result.action = (String) assignmentKindRef[1];
        result.clientRef = (String) assignmentKindRef[2];
        result.at = at;
        return result;
    }

    private static PW_Assignment__c reread(Id assignmentId) {
        return [
            SELECT PW_Status__c, PW_Check_In_Time__c, PW_Check_Out_Time__c, PW_Hours__c, PW_Offline_Refs__c
            FROM PW_Assignment__c
            WHERE Id = :assignmentId
            WITH SYSTEM_MODE
        ];
    }

    private static PW_Identity kioskAt(Id locationId) {
        PW_Kiosk_Device__c device = PW_TestDataFactoryOperations.kioskDevice()
            .put('PW_Location__c', locationId)
            .put('PW_Active__c', true)
            .insertOne();
        return PW_Identity.forKiosk(device.Id, null);
    }

    @IsTest
    static void aLeadGetsTheRosterWithEmergencyContacts() {
        System.runAs(admin()) {
            Contact leo = person('Leo', 'Lead');
            Contact ava = person('Ava', 'Reed');
            PW_Shift__c today = shift('Today Sort', place('North Warehouse').Id, leo.Id);
            booking(today.Id, ava.Id);

            PW_OfflineRosterDto roster = service()
                .getOfflineRoster(new PW_Identity(leo.Id, PW_Identity.MODE_LEAD, null), today.Id);

            Assert.areEqual('Today Sort', roster.shiftName, 'The shift');
            Assert.areEqual(
                PW_KioskOfflineService.dayOf(CHICAGO, today.PW_Start__c)[1],
                roster.expiresAt,
                'Until the end of the day'
            );
            Assert.isNotNull(roster.cachedAt, 'Cached now');
            Assert.areEqual(1, roster.people.size(), 'Ava');
            Assert.areEqual('Ava Reed', roster.people[0].contactName, 'Her full name, for the lead');
            Assert.areEqual('Confirmed', roster.people[0].status, 'Confirmed');
            Assert.areEqual(1, roster.emergencyContacts.size(), 'Her emergency contact');
            Assert.areEqual('Al Reed', roster.emergencyContacts[0].name, 'Who to call');
            Assert.areEqual('555-0110', roster.emergencyContacts[0].phone, 'Their phone');
        }
    }

    @IsTest
    static void aLeadIsRefusedAShiftTheyDoNotLead() {
        System.runAs(admin()) {
            Contact leo = person('Leo', 'Lead');
            Contact rita = person('Rita', 'Other');
            PW_Shift__c south = shift('South Sort', place('South Pantry').Id, rita.Id);
            PW_Identity lead = new PW_Identity(leo.Id, PW_Identity.MODE_LEAD, null);
            try {
                service().getOfflineRoster(lead, south.Id);
                Assert.fail('Refused');
            } catch (PW_Exception error) {
                Assert.areEqual('PW_Error_Hrs_Not_Your_Shift', error.getLabelKey(), 'Not their shift');
            }
            for (Id notAShift : new List<Id>{ leo.Id, null }) {
                try {
                    service().getOfflineRoster(lead, notAShift);
                    Assert.fail('Refused');
                } catch (PW_Exception error) {
                    Assert.areEqual('PW_Error_Hrs_Not_Your_Shift', error.getLabelKey(), 'Not a shift');
                }
            }
        }
    }

    @IsTest
    static void aKioskGetsTodayAtItsOwnPlaceOnly() {
        System.runAs(admin()) {
            PW_Location__c north = place('North Warehouse');
            Contact ava = person('Ava', 'Reed');
            PW_Shift__c today = shift('Today Sort', north.Id, null);
            booking(today.Id, ava.Id);
            booking(shift('South Sort', place('South Pantry').Id, null).Id, ava.Id);
            booking(shiftOn(new List<Object>{ 'Tomorrow Sort', north.Id, null }, 1).Id, ava.Id);

            List<PW_OfflineRosterDto> rosters = service().getKioskOfflineRoster(kioskAt(north.Id));

            Assert.areEqual(1, rosters.size(), 'Only today at North Warehouse');
            Assert.areEqual('Today Sort', rosters[0].shiftName, 'Today Sort');
            Assert.areEqual('Ava R.', rosters[0].people[0].contactName, 'First name and last initial');
            Assert.isNull(rosters[0].people[0].contactId, 'No Contact Id for a kiosk');
            Assert.isTrue(rosters[0].emergencyContacts.isEmpty(), 'No emergency contacts for a kiosk');
        }
    }

    @IsTest
    static void aRetiredKioskGetsNothing() {
        System.runAs(admin()) {
            PW_Kiosk_Device__c device = PW_TestDataFactoryOperations.kioskDevice()
                .put('PW_Active__c', false)
                .insertOne();
            try {
                service().getKioskOfflineRoster(PW_Identity.forKiosk(device.Id, null));
                Assert.fail('Refused');
            } catch (PW_Exception.NotAuthorizedException error) {
                Assert.isNotNull(error.getMessage(), 'Refused');
            }
        }
    }

    @IsTest
    static void offlineActionsReplayInTheOrderTheyHappened() {
        System.runAs(admin()) {
            Contact leo = person('Leo', 'Lead');
            PW_Shift__c today = shift('Today Sort', place('North Warehouse').Id, leo.Id);
            PW_Assignment__c ava = booking(today.Id, person('Ava', 'Reed').Id);
            PW_Assignment__c ben = booking(today.Id, person('Ben', 'Ortiz').Id);
            Datetime now = Datetime.now();
            List<PW_OfflineRosterActionDto> actions = new List<PW_OfflineRosterActionDto>{
                action(new List<Object>{ ava.Id, 'CheckOut', 'dev1-0003' }, now.addHours(-1)),
                action(new List<Object>{ ava.Id, 'CheckIn', 'dev1-0001' }, now.addHours(-3)),
                action(new List<Object>{ ben.Id, 'CheckIn', 'dev1-0002' }, now.addHours(-2))
            };

            List<PW_RosterActionResultDto> results = service()
                .syncOfflineActions(new PW_Identity(leo.Id, PW_Identity.MODE_LEAD, null), actions);

            Assert.areEqual(3, results.size(), 'One result per action');
            for (PW_RosterActionResultDto result : results) {
                Assert.isNull(result.errorKey, 'Applied');
            }
            PW_Assignment__c avaNow = reread(ava.Id);
            Assert.areEqual('Completed', avaNow.PW_Status__c, 'Checked in, then out');
            Assert.areEqual(now.addHours(-3), avaNow.PW_Check_In_Time__c, 'In 3 hours ago');
            Assert.areEqual(now.addHours(-1), avaNow.PW_Check_Out_Time__c, 'Out 1 hour ago');
            Assert.areEqual(2.00, avaNow.PW_Hours__c, 'Two hours');
            Assert.areEqual('dev1-0001,dev1-0003', avaNow.PW_Offline_Refs__c, 'Both refs, in order');
            Assert.areEqual('Checked In', reread(ben.Id).PW_Status__c, 'Ben is in');
        }
    }

    @IsTest
    static void aReplayedClientRefIsAppliedOnce() {
        System.runAs(admin()) {
            Contact leo = person('Leo', 'Lead');
            PW_Shift__c today = shift('Today Sort', place('North Warehouse').Id, leo.Id);
            PW_Assignment__c ava = booking(today.Id, person('Ava', 'Reed').Id);
            PW_Identity lead = new PW_Identity(leo.Id, PW_Identity.MODE_LEAD, null);
            Datetime first = Datetime.now().addHours(-3);
            service()
                .syncOfflineActions(
                    lead,
                    new List<PW_OfflineRosterActionDto>{
                        action(new List<Object>{ ava.Id, 'CheckIn', 'dev1-0001' }, first)
                    }
                );
            List<PW_RosterActionResultDto> again = service()
                .syncOfflineActions(
                    lead,
                    new List<PW_OfflineRosterActionDto>{
                        action(new List<Object>{ ava.Id, 'CheckIn', 'dev1-0001' }, Datetime.now())
                    }
                );
            Assert.areEqual('Checked In', again[0].status, 'Reported as already checked in');
            Assert.isNull(again[0].errorKey, 'Not an error');
            Assert.areEqual(first, reread(ava.Id).PW_Check_In_Time__c, 'The first time stays');
        }
    }

    @IsTest
    static void anActionOutsideTheCallersScopeFailsAlone() {
        System.runAs(admin()) {
            Contact leo = person('Leo', 'Lead');
            PW_Location__c north = place('North Warehouse');
            PW_Assignment__c ava = booking(shift('Today Sort', north.Id, leo.Id).Id, person('Ava', 'Reed').Id);
            PW_Assignment__c avery = booking(
                shift('South Sort', place('South Pantry').Id, person('Rita', 'Other').Id).Id,
                person('Avery', 'Rhodes').Id
            );
            Datetime at = Datetime.now().addMinutes(-10);
            List<PW_RosterActionResultDto> results = service()
                .syncOfflineActions(
                    new PW_Identity(leo.Id, PW_Identity.MODE_LEAD, null),
                    new List<PW_OfflineRosterActionDto>{
                        action(new List<Object>{ ava.Id, 'CheckIn', 'a' }, at),
                        action(new List<Object>{ avery.Id, 'CheckIn', 'b' }, at),
                        action(new List<Object>{ leo.Id, 'CheckIn', 'c' }, at),
                        action(new List<Object>{ ava.Id, 'Dance', 'd' }, at),
                        null
                    }
                );
            Assert.isNull(results[0].errorKey, 'Ava is checked in');
            Assert.areEqual('PW_Error_Hrs_Not_Your_Shift', results[1].errorKey, 'Not Leo\'s shift');
            Assert.areEqual('PW_Error_Hrs_Not_Your_Shift', results[2].errorKey, 'Not an assignment');
            Assert.areEqual('PW_Error_Validation', results[3].errorKey, 'Not an action');
            Assert.areEqual('PW_Error_Hrs_Not_Your_Shift', results[4].errorKey, 'Nothing named');
            Assert.areEqual('Checked In', reread(ava.Id).PW_Status__c, 'Ava is in');
            Assert.areEqual('Confirmed', reread(avery.Id).PW_Status__c, 'Avery is untouched');

            List<PW_RosterActionResultDto> atKiosk = service()
                .syncOfflineActions(
                    kioskAt(north.Id),
                    new List<PW_OfflineRosterActionDto>{
                        action(new List<Object>{ ava.Id, 'CheckOut', 'k1' }, Datetime.now()),
                        action(new List<Object>{ avery.Id, 'CheckIn', 'k2' }, at)
                    }
                );
            Assert.areEqual('Completed', atKiosk[0].status, 'The kiosk checks Ava out');
            Assert.areEqual('PW_Error_Ksk_Not_Here', atKiosk[1].errorKey, 'Avery is not at this kiosk');
        }
    }

    @IsTest
    static void aClientRefLongerThan64IsRefusedAlone() {
        System.runAs(admin()) {
            Contact leo = person('Leo', 'Lead');
            PW_Shift__c sort = shift('Sort', place('North Warehouse').Id, leo.Id);
            PW_Assignment__c ava = booking(sort.Id, person('Ava', 'Reed').Id);
            Datetime at = Datetime.now().addMinutes(-5);

            List<PW_RosterActionResultDto> results = service()
                .syncOfflineActions(
                    new PW_Identity(leo.Id, PW_Identity.MODE_LEAD, null),
                    new List<PW_OfflineRosterActionDto>{
                        action(new List<Object>{ ava.Id, 'CheckIn', 'r'.repeat(65) }, at),
                        action(new List<Object>{ ava.Id, 'CheckIn', 'r'.repeat(64) }, at)
                    }
                );

            Assert.areEqual('PW_Error_Validation', results[0].errorKey, 'A 65-character ref is refused');
            Assert.isNull(results[1].errorKey, 'A 64-character ref is applied');
            Assert.areEqual('r'.repeat(64), reread(ava.Id).PW_Offline_Refs__c, 'Only the short ref is kept');
        }
    }

    @IsTest
    static void moreThan200ActionsAreRefused() {
        System.runAs(admin()) {
            Contact leo = person('Leo', 'Lead');
            List<PW_OfflineRosterActionDto> actions = new List<PW_OfflineRosterActionDto>();
            for (Integer index = 0; index < 201; index++) {
                actions.add(action(new List<Object>{ null, 'CheckIn', 'r' + index }, Datetime.now()));
            }
            try {
                service().syncOfflineActions(new PW_Identity(leo.Id, PW_Identity.MODE_LEAD, null), actions);
                Assert.fail('Refused');
            } catch (PW_Exception error) {
                Assert.areEqual('PW_Error_Too_Many', error.getLabelKey(), 'Too many');
            }
        }
    }

    @IsTest
    static void twoHundredActionsStayInsideTheBudget() {
        System.runAs(admin()) {
            Contact leo = person('Leo', 'Lead');
            PW_Shift__c big = shift('Big Sort', place('North Warehouse').Id, leo.Id);
            List<Contact> people = PW_TestDataFactory.createContacts(200);
            List<Map<Schema.SObjectField, Object>> rows = new List<Map<Schema.SObjectField, Object>>();
            for (Contact each : people) {
                rows.add(
                    new Map<Schema.SObjectField, Object>{
                        PW_Assignment__c.PW_Shift__c => big.Id,
                        PW_Assignment__c.PW_Contact__c => each.Id,
                        PW_Assignment__c.PW_Status__c => 'Confirmed'
                    }
                );
            }
            List<PW_Assignment__c> bookings = PW_TestDataFactoryScheduling.assignment().insertRows(rows);
            List<PW_OfflineRosterActionDto> actions = new List<PW_OfflineRosterActionDto>();
            for (Integer index = 0; index < bookings.size(); index++) {
                actions.add(
                    action(
                        new List<Object>{ bookings[index].Id, 'CheckIn', 'ref' + index },
                        Datetime.now().addMinutes(-index)
                    )
                );
            }
            Test.startTest();
            service().syncOfflineActions(new PW_Identity(leo.Id, PW_Identity.MODE_LEAD, null), actions);
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Test.stopTest();
            Assert.isTrue(queries <= 4, 'At most 4 queries, used ' + queries);
            Assert.isTrue(statements <= 2, 'At most 2 DML statements, used ' + statements);
            Assert.areEqual(
                200,
                [
                    SELECT COUNT()
                    FROM PW_Assignment__c
                    WHERE PW_Shift__c = :big.Id AND PW_Status__c = 'Checked In'
                    WITH SYSTEM_MODE
                ],
                'All 200 are in'
            );
        }
    }
}
