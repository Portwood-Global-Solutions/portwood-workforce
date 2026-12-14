/**
 * Tests for the shift lead and self check-in paths of the Hours Roster service (HRS-001), run as a
 * user with no object access, the way the portal's guest user calls them.
 */
@IsTest(testFor='ApexClass:PW_HoursRosterSystem, ApexClass:PW_HoursSelfCheckIn')
private class PW_HoursRosterSystemTest {
    private static final String CODE = 'SORT2027';

    private static PW_IHoursRosterService service() {
        return PW_HoursServices.roster();
    }

    // Someone with no object access at all, like the portal's guest user.
    private static User portalCaller() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
    }

    private static PW_Identity lead(Id contactId) {
        return new PW_Identity(contactId, PW_Identity.MODE_LEAD, null);
    }

    private static PW_Identity volunteer(Id contactId) {
        return new PW_Identity(contactId, PW_Identity.MODE_MAGIC_LINK, null);
    }

    // A shift starting now (or days from now), led by a Contact, at a place with a 200 m geofence.
    private static PW_Shift__c ledShift(Id leadId, Integer daysAway, String code) {
        PW_Program__c program = PW_TestDataFactoryPrograms.program().insertOne();
        PW_Role__c role = PW_TestDataFactoryPrograms.role().withProgram(program.Id).insertOne();
        PW_Location__c place = PW_TestDataFactoryPrograms.location()
            .put('PW_Geolocation__Latitude__s', 41.8781)
            .put('PW_Geolocation__Longitude__s', -87.6298)
            .put('PW_Geofence_Meters__c', 200)
            .insertOne();
        Datetime startAt = Datetime.now().addDays(daysAway);
        return PW_TestDataFactoryScheduling.shift()
            .withRole(role.Id)
            .withStart(startAt)
            .withEnd(startAt.addHours(2))
            .withCapacity(250)
            .withStatus('Open')
            .put('PW_Location__c', place.Id)
            .put('PW_Lead_Contact__c', leadId)
            .put('PW_Check_In_Ref__c', code)
            .insertOne();
    }

    private static List<PW_Assignment__c> team(Id shiftId, Integer size) {
        return PW_TestDataFactoryScheduling.assignment().withShift(shiftId).withStatus('Confirmed').insertMany(size);
    }

    private static PW_RosterActionDto tap(Id assignmentId, String kind) {
        PW_RosterActionDto action = new PW_RosterActionDto();
        action.assignmentId = assignmentId;
        action.action = kind;
        action.at = Datetime.now();
        return action;
    }

    private static String statusOf(Id assignmentId) {
        return [SELECT PW_Status__c FROM PW_Assignment__c WHERE Id = :assignmentId WITH SYSTEM_MODE].PW_Status__c;
    }

    private static PW_SelfCheckInRequestDto scan(String code, Decimal latitude, Decimal longitude) {
        PW_SelfCheckInRequestDto request = new PW_SelfCheckInRequestDto();
        request.shiftCode = code;
        request.latitude = latitude;
        request.longitude = longitude;
        return request;
    }

    private abstract class Attempt {
        protected abstract void run();

        String refusal() {
            try {
                run();
            } catch (PW_Exception error) {
                return error.getLabelKey();
            }
            return null;
        }
    }

    private class LeadCall extends Attempt {
        private final PW_Identity identity;
        private final Id assignmentId;
        private final Id shiftId;
        LeadCall(PW_Identity identity, Id assignmentId, Id shiftId) {
            this.identity = identity;
            this.assignmentId = assignmentId;
            this.shiftId = shiftId;
        }
        protected override void run() {
            if (assignmentId != null) {
                service().applyLedRosterActions(identity, new List<PW_RosterActionDto>{ tap(assignmentId, 'CheckIn') });
                return;
            }
            PW_CloseOutRequestDto request = new PW_CloseOutRequestDto();
            request.shiftId = shiftId;
            service().closeOutLedShift(identity, request);
        }
    }

    private class WalkInCall extends Attempt {
        private final PW_Identity identity;
        private final Id shiftId;
        WalkInCall(PW_Identity identity, Id shiftId) {
            this.identity = identity;
            this.shiftId = shiftId;
        }
        protected override void run() {
            PW_WalkInRequestDto request = new PW_WalkInRequestDto();
            request.shiftId = shiftId;
            request.firstName = 'Rosa';
            request.lastName = 'Diaz';
            service().addLedWalkIn(identity, request);
        }
    }

    private class ScanCall extends Attempt {
        private final PW_Identity identity;
        private final PW_SelfCheckInRequestDto request;
        ScanCall(PW_Identity identity, PW_SelfCheckInRequestDto request) {
            this.identity = identity;
            this.request = request;
        }
        protected override void run() {
            service().selfCheckIn(identity, request);
        }
    }

    @IsTest
    static void aLeadChecksInTheTeamAndClosesOut() {
        Contact lee = PW_TestDataFactory.contact().insertOne();
        PW_Shift__c foodSort = ledShift(lee.Id, 0, CODE);
        List<PW_Assignment__c> people = team(foodSort.Id, 3);
        List<PW_RosterActionResultDto> taps;
        PW_CloseOutResultDto closed;
        System.runAs(portalCaller()) {
            taps = service()
                .applyLedRosterActions(
                    lead(lee.Id),
                    new List<PW_RosterActionDto>{ tap(people[0].Id, 'CheckIn'), tap(people[1].Id, 'CheckIn') }
                );
            PW_CloseOutRequestDto request = new PW_CloseOutRequestDto();
            request.shiftId = foodSort.Id;
            request.attendedAssignmentIds = new List<Id>{ people[0].Id, people[1].Id };
            request.noShowAssignmentIds = new List<Id>{ people[2].Id };
            closed = service().closeOutLedShift(lead(lee.Id), request);
        }

        Assert.areEqual('Checked In', taps[0].status, 'Ana is checked in');
        Assert.isNull(taps[1].errorKey, 'Ben is checked in too');
        Assert.areEqual(2, closed.completed, 'Two came');
        Assert.areEqual(1, closed.noShows, 'One no-show');
        Assert.areEqual('Completed', statusOf(people[0].Id), 'Ana is done');
        Assert.areEqual('No Show', statusOf(people[2].Id), 'Dee did not come');
    }

    @IsTest
    static void aLeadAddsAWalkInToday() {
        Contact lee = PW_TestDataFactory.contact().insertOne();
        PW_Shift__c foodSort = ledShift(lee.Id, 0, CODE);
        PW_Shift__c later = ledShift(lee.Id, 2, 'LATER001');
        PW_WalkInResultDto added;
        String notToday;
        System.runAs(portalCaller()) {
            PW_WalkInRequestDto request = new PW_WalkInRequestDto();
            request.shiftId = foodSort.Id;
            request.firstName = 'Sam';
            request.lastName = 'Lee';
            request.email = 'sam.lee@example.org';
            added = service().addLedWalkIn(lead(lee.Id), request);
            notToday = new WalkInCall(lead(lee.Id), later.Id).refusal();
        }

        Assert.isFalse(added.matchedExisting, 'Sam is new');
        Assert.isTrue(added.waiverNeeded, 'Sam still needs a waiver');
        Assert.areEqual('Checked In', statusOf(added.assignmentId), 'Sam is checked in');
        Assert.areEqual('PW_Error_Hrs_Shift_Not_Today', notToday, 'Walk-ins only on the day');
    }

    @IsTest
    static void aLeadCannotTouchShiftsTheyDoNotLead() {
        Contact lee = PW_TestDataFactory.contact().insertOne();
        Contact kim = PW_TestDataFactory.contact().insertOne();
        PW_Shift__c pantry = ledShift(kim.Id, 0, CODE);
        Id booked = team(pantry.Id, 1)[0].Id;
        Id notABooking = pantry.Id;

        List<String> keys = new List<String>();
        System.runAs(portalCaller()) {
            keys.add(new LeadCall(lead(lee.Id), booked, null).refusal());
            keys.add(new LeadCall(lead(lee.Id), null, pantry.Id).refusal());
            keys.add(new WalkInCall(lead(lee.Id), pantry.Id).refusal());
            keys.add(new LeadCall(lead(lee.Id), notABooking, null).refusal());
            keys.add(new LeadCall(volunteer(kim.Id), booked, null).refusal());
            keys.add(new LeadCall(null, booked, null).refusal());
        }

        Assert.areEqual(
            new List<String>{
                'PW_Error_Hrs_Not_Your_Shift',
                'PW_Error_Hrs_Not_Your_Shift',
                'PW_Error_Hrs_Not_Your_Shift',
                'PW_Error_Hrs_Not_Your_Shift',
                'PW_Error_Not_Authorized',
                'PW_Error_Not_Authorized'
            },
            keys,
            'Other leads and non-bookings are not yours (A21); only sessions without the lead scope are not authorized'
        );
        Assert.areEqual('Confirmed', statusOf(booked), 'Nothing changed');
    }

    @IsTest
    static void aLeadApplies200ActionsInOneCall() {
        Contact lee = PW_TestDataFactory.contact().insertOne();
        PW_Shift__c foodSort = ledShift(lee.Id, 0, CODE);
        List<PW_RosterActionDto> taps = new List<PW_RosterActionDto>();
        for (PW_Assignment__c booking : team(foodSort.Id, 200)) {
            taps.add(tap(booking.Id, 'CheckIn'));
        }
        Integer queries;
        Integer dml;
        System.runAs(portalCaller()) {
            Test.startTest();
            service().applyLedRosterActions(lead(lee.Id), taps);
            queries = Limits.getQueries();
            dml = Limits.getDmlStatements();
            Test.stopTest();
        }

        Assert.areEqual(
            200,
            [SELECT COUNT() FROM PW_Assignment__c WHERE PW_Status__c = 'Checked In' WITH SYSTEM_MODE],
            'All 200 are checked in'
        );
        Assert.isTrue(queries <= 5, 'Within 5 SOQL: ' + queries);
        Assert.isTrue(dml <= 2, 'Within 2 DML: ' + dml);
    }

    @IsTest
    static void aVolunteerChecksInWithTheShiftsCode() {
        Contact lee = PW_TestDataFactory.contact().insertOne();
        Contact ana = PW_TestDataFactory.contact().insertOne();
        PW_Shift__c foodSort = ledShift(lee.Id, 0, CODE);
        PW_Assignment__c booking = PW_TestDataFactoryScheduling.assignment()
            .withShift(foodSort.Id)
            .withContact(ana.Id)
            .withStatus('Confirmed')
            .insertOne();
        PW_RosterActionResultDto result;
        String again;
        System.runAs(portalCaller()) {
            result = service().selfCheckIn(volunteer(ana.Id), scan(' ' + CODE + ' ', 41.8782, -87.6297));
            again = new ScanCall(volunteer(ana.Id), scan(CODE, 41.8782, -87.6297)).refusal();
        }

        Assert.areEqual(booking.Id, result.assignmentId, 'Their own booking');
        Assert.areEqual('Checked In', result.status, 'Checked in');
        Assert.areEqual('PW_Error_Hrs_Already_Checked_In', again, 'Only once');
    }

    @IsTest
    static void selfCheckInsThatCannotBeDoneAreRefused() {
        Contact lee = PW_TestDataFactory.contact().insertOne();
        Contact ana = PW_TestDataFactory.contact().insertOne();
        PW_Shift__c foodSort = ledShift(lee.Id, 0, CODE);
        ledShift(lee.Id, 1, 'TOMORROW');
        Id booked = PW_TestDataFactoryScheduling.assignment()
            .withShift(foodSort.Id)
            .withContact(ana.Id)
            .withStatus('Confirmed')
            .insertOne()
            .Id;

        List<String> keys = new List<String>();
        System.runAs(portalCaller()) {
            keys.add(new ScanCall(volunteer(ana.Id), scan('NOPE', null, null)).refusal());
            keys.add(new ScanCall(volunteer(ana.Id), scan(CODE, 40.7128, -74.0060)).refusal());
            keys.add(new ScanCall(volunteer(ana.Id), scan(CODE, null, null)).refusal());
            keys.add(new ScanCall(volunteer(ana.Id), scan(CODE, 41.8, null)).refusal());
            keys.add(new ScanCall(volunteer(ana.Id), scan(CODE, 91, 0)).refusal());
            keys.add(new ScanCall(volunteer(ana.Id), scan('', null, null)).refusal());
            keys.add(new ScanCall(volunteer(ana.Id), scan('TOMORROW', null, null)).refusal());
            keys.add(new ScanCall(volunteer(lee.Id), scan(CODE, 41.8782, -87.6297)).refusal());
            keys.add(
                new ScanCall(new PW_Identity(ana.Id, PW_Identity.MODE_KIOSK, null), scan(CODE, null, null)).refusal()
            );
        }

        Assert.areEqual(
            new List<String>{
                'PW_Error_Hrs_Bad_Code',
                'PW_Error_Hrs_Too_Far',
                'PW_Error_Hrs_Too_Far',
                'PW_Error_Validation',
                'PW_Error_Validation',
                'PW_Error_Validation',
                'PW_Error_Hrs_Shift_Not_Today',
                'PW_Error_Hrs_Bad_Code',
                'PW_Error_Not_Authorized'
            },
            keys,
            'Each refusal names its reason; a code for a shift the person is not on is a bad code'
        );
        Assert.areEqual('Confirmed', statusOf(booked), 'Still not checked in');
    }

    @IsTest
    static void guessingCodesIsSlowedDown() {
        Contact ana = PW_TestDataFactory.contact().insertOne();
        List<String> keys = new List<String>();
        System.runAs(portalCaller()) {
            for (Integer i = 0; i < 11; i++) {
                keys.add(new ScanCall(volunteer(ana.Id), scan('GUESS' + i, null, null)).refusal());
            }
        }

        Assert.areEqual('PW_Error_Hrs_Bad_Code', keys[9], 'Ten tries an hour');
        Assert.areEqual('PW_Error_Rate_Limited', keys[10], 'The eleventh waits');
    }
}
