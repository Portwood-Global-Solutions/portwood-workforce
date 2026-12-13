/**
 * Tests for PW_AssignmentStaffService (card ASG-001): assign, cancel, roster, schedule, and ratings,
 * with Eligibility, Messaging, and Waitlist swapped for a double so each rule is tested alone.
 */
@IsTest(
    testFor='ApexClass:PW_AssignmentStaffService, ApexClass:PW_AssignmentStaffSelector, ApexClass:PW_AssignmentBooking, ApexClass:PW_AssignmentNotices, ApexClass:PW_AssignmentViews, ApexClass:PW_AssignmentChecks'
)
private class PW_AssignmentStaffServiceTest {
    private static Doubles doubles = new Doubles();

    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private static PW_IAssignmentStaffService service() {
        PW_ServiceRegistry.setOverride('PW_EligibilityChecksService', doubles);
        PW_ServiceRegistry.setOverride('PW_MessagingSendsService', doubles);
        PW_ServiceRegistry.setOverride('PW_WaitlistCoreService', doubles);
        return PW_AssignmentServices.staff();
    }

    private static PW_Shift__c shift(Integer capacity, Datetime startsAt) {
        return PW_TestDataFactoryScheduling.shift()
            .withCapacity(capacity)
            .withStart(startsAt)
            .withEnd(startsAt.addHours(3))
            .insertOne();
    }

    private static List<Contact> people(List<String> lastNames) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (String lastName : lastNames) {
            rows.add(
                new Map<SObjectField, Object>{ Contact.LastName => lastName, Contact.PW_Shifts_Completed__c => 0 }
            );
        }
        return PW_TestDataFactory.createContacts(rows);
    }

    private static List<Contact> many(Integer count) {
        List<String> names = new List<String>();
        for (Integer i = 0; i < count; i++) {
            names.add('Person ' + i);
        }
        return people(names);
    }

    private static List<PW_Assignment__c> book(Id shiftId, List<Contact> contacts, String status) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Contact person : contacts) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Assignment__c.PW_Shift__c => shiftId,
                    PW_Assignment__c.PW_Contact__c => person.Id,
                    PW_Assignment__c.PW_Status__c => status
                }
            );
        }
        return PW_TestDataFactoryScheduling.assignment().insertRows(rows);
    }

    private static PW_AssignRequestDto request(Id shiftId, List<Contact> contacts, String notify) {
        PW_AssignRequestDto dto = new PW_AssignRequestDto();
        dto.shiftId = shiftId;
        dto.contactIds = new List<Id>(new Map<Id, Contact>(contacts).keySet());
        dto.notify = notify;
        return dto;
    }

    private static PW_CancelRequestDto cancelRequest(List<PW_Assignment__c> rows, String notify) {
        PW_CancelRequestDto dto = new PW_CancelRequestDto();
        dto.assignmentIds = new List<Id>(new Map<Id, PW_Assignment__c>(rows).keySet());
        dto.notify = notify;
        dto.reason = 'Moved away';
        return dto;
    }

    private static List<PW_Assignment__c> bookingsOn(Id shiftId) {
        return [
            SELECT
                PW_Contact__c,
                PW_Status__c,
                PW_Source__c,
                PW_Waitlist_Position__c,
                PW_Cancelled_On__c,
                PW_Cancel_Reason__c,
                PW_Staff_Rating__c
            FROM PW_Assignment__c
            WHERE PW_Shift__c = :shiftId
            WITH SYSTEM_MODE
            ORDER BY CreatedDate, Id
        ];
    }

    private static String labelOf(String action, Object input) {
        return labelOf(action, input, null);
    }

    private static String labelOf(String action, Object input, Object extra) {
        try {
            new Runner(input, extra).call(action, null);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    @IsTest
    static void assignConfirmsWaitlistsAndRefusesWithReasons() {
        System.runAs(runner()) {
            PW_Shift__c target = shift(2, Datetime.now().addDays(1));
            book(target.Id, people(new List<String>{ 'Dee' }), 'Confirmed');
            List<Contact> trio = people(new List<String>{ 'Ana', 'Ben', 'Cal' });
            doubles.block(trio[1].Id, 'MissingWaiver');

            Test.startTest();
            List<PW_AssignmentResultDto> results = service().assignPeople(request(target.Id, trio, 'Email'));
            Integer queries = Limits.getQueries();
            Integer dml = Limits.getDmlStatements();
            Test.stopTest();

            Assert.areEqual(3, results.size(), 'one result per person');
            Assert.areEqual('Confirmed', results[0].status, 'Ana fills the open spot');
            Assert.isNotNull(results[0].assignmentId, 'Ana is booked');
            Assert.areEqual('Requested', results[1].status, 'Ben is not eligible');
            Assert.isNull(results[1].assignmentId, 'Ben gets no booking');
            Assert.areEqual('MissingWaiver', results[1].reasons[0].code, 'Ben comes back with his reason');
            Assert.areEqual('Waitlisted', results[2].status, 'Cal joins the line');
            Assert.areEqual(1, results[2].waitlistPosition, 'Cal is first in line');
            List<PW_Assignment__c> rows = bookingsOn(target.Id);
            Assert.areEqual(3, rows.size(), 'Dee, Ana, and Cal are on the shift');
            Assert.areEqual('Console', rows[1].PW_Source__c, 'staff bookings come from the Console');
            Assert.areEqual(1, rows[2].PW_Waitlist_Position__c, 'Cal has his place saved');
            Assert.areEqual(2, PW_AssignmentBooking.published.size(), 'one event per new booking');
            Assert.areEqual('PW_Shift_Confirmation', doubles.sent[0].templateKey, 'Ana is confirmed by email');
            Assert.areEqual(trio[0].Id, doubles.sent[0].contactId, 'the confirmation goes to Ana');
            Assert.isTrue(doubles.sent[0].mergeValues.containsKey('manageLink'), 'the email carries the manage link');
            Assert.areEqual('PW_Waitlist_Joined', doubles.sent[1].templateKey, 'Cal hears he is in line');
            Assert.areEqual('1', doubles.sent[1].mergeValues.get('position'), 'with his place');
            Assert.isTrue(queries <= 14, 'within 14 SOQL: ' + queries);
            Assert.isTrue(dml <= 3, 'within 3 DML: ' + dml);
        }
    }

    @IsTest
    static void assignKeepsAnExistingBooking() {
        System.runAs(runner()) {
            PW_Shift__c target = shift(5, Datetime.now().addDays(1));
            List<Contact> ana = people(new List<String>{ 'Ana' });
            PW_Assignment__c existing = book(target.Id, ana, 'Confirmed')[0];

            List<PW_AssignmentResultDto> results = service().assignPeople(request(target.Id, ana, 'None'));

            Assert.areEqual(existing.Id, results[0].assignmentId, 'the booking she has is returned');
            Assert.areEqual(1, bookingsOn(target.Id).size(), 'no second booking');
            Assert.isTrue(PW_AssignmentBooking.published.isEmpty(), 'nothing changed');
        }
    }

    @IsTest
    static void assignRefusesAFullShiftWhenWaitlistsAreOff() {
        System.runAs(runner()) {
            PW_Shift__c target = shift(1, Datetime.now().addDays(1));
            book(target.Id, people(new List<String>{ 'Dee' }), 'Confirmed');
            List<Contact> ana = people(new List<String>{ 'Ana' });
            PW_AssignmentBooking.waitlistsOnOverride = false;

            String label = labelOf('assign', request(target.Id, ana, 'None'));

            Assert.areEqual('PW_Error_Asg_Shift_Full', label, 'the shift is full');
            Assert.areEqual(1, bookingsOn(target.Id).size(), 'Ana is not booked');
            Assert.isTrue(PW_AssignmentBooking.published.isEmpty(), 'no event');
        }
    }

    @IsTest
    static void assignRefusesBadRequests() {
        System.runAs(runner()) {
            PW_Shift__c target = shift(300, Datetime.now().addDays(1));
            List<Contact> ana = people(new List<String>{ 'Ana' });
            PW_AssignRequestDto noShift = request(null, ana, 'None');
            PW_AssignRequestDto badNotify = request(target.Id, ana, 'Text');
            PW_AssignRequestDto longReason = request(target.Id, ana, 'None');
            longReason.overrideReason = 'x'.repeat(256);
            PW_AssignRequestDto tooMany = request(target.Id, ana, 'None');
            for (Integer i = 0; i < 200; i++) {
                tooMany.contactIds.add(ana[0].Id);
            }
            Contact gone = people(new List<String>{ 'Gone' })[0];
            PW_AssignRequestDto missingPerson = request(target.Id, new List<Contact>{ gone }, 'None');
            delete gone;
            PW_Shift__c deleted = shift(1, Datetime.now().addDays(1));
            PW_AssignRequestDto missingShift = request(deleted.Id, ana, 'None');
            delete deleted;
            service();

            Assert.areEqual('PW_Error_Validation', labelOf('assign', null), 'no request');
            Assert.areEqual('PW_Error_Validation', labelOf('assign', noShift), 'no shift');
            Assert.areEqual('PW_Error_Validation', labelOf('assign', badNotify), 'bad notify');
            Assert.areEqual('PW_Error_Validation', labelOf('assign', longReason), 'reason too long');
            Assert.areEqual('PW_Error_Too_Many', labelOf('assign', tooMany), 'more than 200');
            Assert.areEqual('PW_Error_Not_Found', labelOf('assign', missingShift), 'deleted shift');
            Assert.areEqual('PW_Error_Not_Found', labelOf('assign', missingPerson), 'deleted person');
            Assert.areEqual(0, bookingsOn(target.Id).size(), 'nothing is booked');
        }
    }

    @IsTest
    static void assignTwoHundredPeopleInOneCall() {
        System.runAs(runner()) {
            PW_Shift__c target = shift(200, Datetime.now().addDays(1));
            List<Contact> crowd = many(200);

            Test.startTest();
            List<PW_AssignmentResultDto> results = service().assignPeople(request(target.Id, crowd, 'None'));
            Integer queries = Limits.getQueries();
            Integer dml = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            Test.stopTest();

            Assert.areEqual(200, results.size(), 'one result each');
            Assert.areEqual(
                200,
                [SELECT COUNT() FROM PW_Assignment__c WHERE PW_Status__c = 'Confirmed' WITH SYSTEM_MODE],
                'all confirmed'
            );
            Assert.areEqual(200, PW_AssignmentBooking.published.size(), 'one event each');
            Assert.isTrue(doubles.sent.isEmpty(), 'notify None sends nothing');
            Assert.isTrue(queries <= 14, 'within 14 SOQL: ' + queries);
            Assert.isTrue(dml <= 3, 'within 3 DML: ' + dml);
            Assert.isTrue(cpu <= 4000, 'within 4000 ms CPU: ' + cpu);
        }
    }

    @IsTest
    static void cancelFreesTheSpotAndTellsThePerson() {
        System.runAs(runner()) {
            PW_Shift__c target = shift(2, Datetime.now().addDays(1));
            List<PW_Assignment__c> booked = book(target.Id, people(new List<String>{ 'Ana', 'Ben' }), 'Confirmed');
            book(target.Id, people(new List<String>{ 'Cal' }), 'Waitlisted');

            Test.startTest();
            List<PW_AssignmentResultDto> results = service()
                .cancelAssignments(cancelRequest(new List<PW_Assignment__c>{ booked[0] }, 'Email'));
            Integer queries = Limits.getQueries();
            Integer dml = Limits.getDmlStatements();
            Test.stopTest();

            Assert.areEqual('Cancelled', results[0].status, 'Ana is cancelled');
            PW_Assignment__c ana = bookingsOn(target.Id)[0];
            Assert.areEqual('Cancelled', ana.PW_Status__c, 'saved as cancelled');
            Assert.areEqual('Moved away', ana.PW_Cancel_Reason__c, 'with the reason');
            Assert.areEqual(Date.today(), ana.PW_Cancelled_On__c.date(), 'cancelled today');
            Assert.areEqual('PW_Booking_Cancelled', doubles.sent[0].templateKey, 'Ana is told');
            Assert.isTrue(
                doubles.sent[0].mergeValues.get('findShiftsLink').endsWith('/#/shifts'),
                'with a link to find shifts'
            );
            Assert.areEqual(new List<Id>{ target.Id }, doubles.promoted, 'the waitlist fills the spot');
            Assert.areEqual(
                'Confirmed',
                PW_AssignmentBooking.published[0].PW_Old_Status__c,
                'the event has the old status'
            );
            Assert.isTrue(queries <= 8, 'within 8 SOQL: ' + queries);
            Assert.isTrue(dml <= 2, 'within 2 DML: ' + dml);
        }
    }

    @IsTest
    static void cancelWithNotifyNoneSendsNothingAndSkipsCancelled() {
        System.runAs(runner()) {
            PW_Shift__c target = shift(2, Datetime.now().addDays(1));
            List<PW_Assignment__c> rows = book(target.Id, people(new List<String>{ 'Ana' }), 'Waitlisted');
            rows.addAll(book(target.Id, people(new List<String>{ 'Ben' }), 'Cancelled'));

            Test.startTest();
            List<PW_AssignmentResultDto> results = service().cancelAssignments(cancelRequest(rows, 'None'));
            Test.stopTest();

            Assert.areEqual('Cancelled', results[0].status, 'Ana is cancelled');
            Assert.areEqual('Cancelled', results[1].status, 'Ben stays cancelled');
            Assert.areEqual(1, PW_AssignmentBooking.published.size(), 'only Ana changed');
            Assert.isTrue(doubles.sent.isEmpty(), 'no email');
            Assert.isTrue(doubles.promoted.isEmpty(), 'a waitlisted booking frees no spot');
        }
    }

    @IsTest
    static void cancelTwoHundredInOneCall() {
        System.runAs(runner()) {
            PW_Shift__c target = shift(200, Datetime.now().addDays(1));
            List<PW_Assignment__c> rows = book(target.Id, many(200), 'Confirmed');

            Test.startTest();
            service().cancelAssignments(cancelRequest(rows, 'None'));
            Integer queries = Limits.getQueries();
            Integer dml = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            Test.stopTest();

            Assert.areEqual(
                200,
                [SELECT COUNT() FROM PW_Assignment__c WHERE PW_Status__c = 'Cancelled' WITH SYSTEM_MODE],
                'all cancelled'
            );
            Assert.isTrue(queries <= 8, 'within 8 SOQL: ' + queries);
            Assert.isTrue(dml <= 2, 'within 2 DML: ' + dml);
            Assert.isTrue(cpu <= 3000, 'within 3000 ms CPU: ' + cpu);
        }
    }

    @IsTest
    static void cancelRefusesBadRequests() {
        System.runAs(runner()) {
            PW_Shift__c target = shift(2, Datetime.now().addDays(1));
            List<PW_Assignment__c> rows = book(target.Id, people(new List<String>{ 'Ana' }), 'Confirmed');
            PW_CancelRequestDto tooMany = cancelRequest(rows, 'None');
            for (Integer i = 0; i < 200; i++) {
                tooMany.assignmentIds.add(rows[0].Id);
            }
            PW_Assignment__c gone = book(target.Id, people(new List<String>{ 'Gone' }), 'Confirmed')[0];
            PW_CancelRequestDto missing = cancelRequest(new List<PW_Assignment__c>{ gone }, 'None');
            delete gone;
            service();

            Assert.areEqual('PW_Error_Validation', labelOf('cancel', null), 'no request');
            Assert.areEqual('PW_Error_Validation', labelOf('cancel', cancelRequest(rows, null)), 'no notify');
            Assert.areEqual('PW_Error_Too_Many', labelOf('cancel', tooMany), 'more than 200');
            Assert.areEqual('PW_Error_Not_Found', labelOf('cancel', missing), 'deleted booking');
            Assert.areEqual('Confirmed', bookingsOn(target.Id)[0].PW_Status__c, 'Ana is still booked');
        }
    }

    @IsTest
    static void rosterListsEveryoneAndFlagsFirstTimers() {
        System.runAs(runner()) {
            PW_Location__c warehouse = PW_TestDataFactoryPrograms.location().put('Name', 'Main Warehouse').insertOne();
            PW_Shift__c target = PW_TestDataFactoryScheduling.shift()
                .withCapacity(5)
                .put('Name', 'Saturday Food Sort')
                .put('PW_Location__c', warehouse.Id)
                .insertOne();
            List<Contact> crew = PW_TestDataFactory.createContacts(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{ Contact.LastName => 'Ana', Contact.PW_Shifts_Completed__c => 4 },
                    new Map<SObjectField, Object>{ Contact.LastName => 'Ben' }
                }
            );
            book(target.Id, crew, 'Confirmed');
            book(target.Id, people(new List<String>{ 'Dee' }), 'Cancelled');

            Test.startTest();
            List<PW_AssignmentViewDto> roster = service().listShiftRoster(target.Id);
            Integer queries = Limits.getQueries();
            Test.stopTest();

            Assert.areEqual(3, roster.size(), 'Ana, Ben, and Dee');
            Map<String, PW_AssignmentViewDto> byName = new Map<String, PW_AssignmentViewDto>();
            for (PW_AssignmentViewDto line : roster) {
                byName.put(line.contactName, line);
                Assert.areEqual('Saturday Food Sort', line.shiftName, 'shift name');
                Assert.areEqual('Main Warehouse', line.locationName, 'place');
                Assert.areEqual('Volunteer', line.workerType, 'worker type');
                Assert.isNotNull(line.roleName, 'role name');
            }
            Assert.isFalse(byName.get('Ana').firstShift, 'Ana has done shifts before');
            Assert.isTrue(byName.get('Ben').firstShift, 'Ben is new');
            Assert.areEqual('Cancelled', byName.get('Dee').status, 'Dee shows as cancelled');
            Assert.isTrue(queries <= 3, 'within 3 SOQL: ' + queries);
            Assert.areEqual('PW_Error_Not_Found', labelOf('roster', null), 'no shift');
        }
    }

    @IsTest
    static void scheduleListsOnlyTheRange() {
        System.runAs(runner()) {
            Contact ana = people(new List<String>{ 'Ana' })[0];
            List<Contact> justAna = new List<Contact>{ ana };
            PW_Assignment__c past = book(shift(5, Datetime.now().addDays(-10)).Id, justAna, 'Completed')[0];
            past.PW_Hours__c = 3;
            update past;
            book(shift(5, Datetime.now().addDays(5)).Id, justAna, 'Confirmed');
            book(shift(5, Datetime.now().addDays(60)).Id, justAna, 'Confirmed');
            PW_DateRangeDto range = new PW_DateRangeDto();
            range.startDate = Date.today().addDays(-30);
            range.endDate = Date.today().addDays(30);

            Test.startTest();
            List<PW_AssignmentViewDto> lines = service().listPersonSchedule(ana.Id, range);
            Integer queries = Limits.getQueries();
            Test.stopTest();

            Assert.areEqual(2, lines.size(), 'the shift in 60 days is outside the range');
            Assert.areEqual(3, lines[0].hours, 'the finished shift has its hours');
            Assert.areEqual('Confirmed', lines[1].status, 'then the one in 5 days');
            Assert.isTrue(queries <= 2, 'within 2 SOQL: ' + queries);
            PW_DateRangeDto backwards = new PW_DateRangeDto();
            backwards.startDate = range.endDate;
            backwards.endDate = range.startDate;
            Assert.areEqual('PW_Error_Validation', labelOf('schedule', ana.Id, backwards), 'end before start');
            Contact gone = people(new List<String>{ 'Gone' })[0];
            delete gone;
            Assert.areEqual('PW_Error_Not_Found', labelOf('schedule', gone.Id, range), 'deleted person');
        }
    }

    @IsTest
    static void ratingsSaveAndBadLinesFailAlone() {
        System.runAs(runner()) {
            PW_Shift__c ended = shift(5, Datetime.now().addDays(-1));
            List<PW_Assignment__c> rows = book(ended.Id, people(new List<String>{ 'Ana', 'Ben', 'Cal' }), 'Completed');
            rows.addAll(book(ended.Id, people(new List<String>{ 'Dee' }), 'Confirmed'));
            List<PW_AssignmentRatingDto> ratings = new List<PW_AssignmentRatingDto>{
                rating(rows[0].Id, 5),
                rating(rows[1].Id, 6),
                rating(rows[2].Id, 3),
                rating(rows[2].Id, 4),
                rating(rows[3].Id, 4),
                rating(null, 4)
            };

            Test.startTest();
            List<PW_RecordResultDto> results = service().rateAssignments(ratings);
            Integer queries = Limits.getQueries();
            Integer dml = Limits.getDmlStatements();
            Test.stopTest();

            Assert.isTrue(results[0].success, 'Ana is rated');
            Assert.areEqual('PW_Error_Validation', results[1].errorKey, '6 is out of range');
            Assert.isTrue(results[2].success, 'Cal is rated');
            Assert.areEqual('PW_Error_Validation', results[3].errorKey, 'a second rating for Cal in one call');
            Assert.areEqual('PW_Error_Validation', results[4].errorKey, 'Dee has not finished');
            Assert.areEqual('PW_Error_Not_Found', results[5].errorKey, 'no assignment');
            List<PW_Assignment__c> saved = bookingsOn(ended.Id);
            Assert.areEqual(5, saved[0].PW_Staff_Rating__c, 'Ana has 5');
            Assert.isNull(saved[1].PW_Staff_Rating__c, 'Ben has none');
            Assert.areEqual(3, saved[2].PW_Staff_Rating__c, 'Cal has 3');
            Assert.isTrue(queries <= 1, 'within 1 SOQL: ' + queries);
            Assert.isTrue(dml <= 1, 'within 1 DML: ' + dml);
        }
    }

    @IsTest
    static void rateTwoHundredInOneCall() {
        System.runAs(runner()) {
            List<PW_Assignment__c> rows = book(shift(200, Datetime.now().addDays(-1)).Id, many(200), 'Completed');
            List<PW_AssignmentRatingDto> ratings = new List<PW_AssignmentRatingDto>();
            for (PW_Assignment__c row : rows) {
                ratings.add(rating(row.Id, 4));
            }
            List<PW_AssignmentRatingDto> tooMany = ratings.clone();
            tooMany.add(rating(rows[0].Id, 4));

            Test.startTest();
            List<PW_RecordResultDto> results = service().rateAssignments(ratings);
            Integer queries = Limits.getQueries();
            Integer cpu = Limits.getCpuTime();
            Test.stopTest();

            Assert.areEqual(200, results.size(), 'one result each');
            Assert.areEqual(
                200,
                [SELECT COUNT() FROM PW_Assignment__c WHERE PW_Staff_Rating__c = 4 WITH SYSTEM_MODE],
                'all rated'
            );
            Assert.isTrue(queries <= 1, 'within 1 SOQL: ' + queries);
            Assert.isTrue(cpu <= 800, 'within 800 ms CPU: ' + cpu);
            Assert.areEqual('PW_Error_Too_Many', labelOf('rate', tooMany), 'more than 200');
            Assert.areEqual('PW_Error_Validation', labelOf('rate', new List<PW_AssignmentRatingDto>()), 'none');
        }
    }

    @IsTest
    static void aUserWithoutPortwoodAccessSeesAndChangesNothing() {
        PW_Shift__c target = shift(5, Datetime.now().addDays(1));
        List<Contact> ben = people(new List<String>{ 'Ben' });
        User outsider = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        PW_AssignRequestDto dto = request(target.Id, ben, 'None');
        Boolean refused = false;

        System.runAs(outsider) {
            try {
                service().assignPeople(dto);
            } catch (Exception error) {
                refused = true;
            }
        }

        Assert.isTrue(refused, 'the call is refused');
        Assert.areEqual(0, bookingsOn(target.Id).size(), 'Ben is not booked');
    }

    @IsTest
    static void noticeJobLogsWhenMessagingIsNotBuilt() {
        System.runAs(runner()) {
            PW_TemplatedSendDto email = new PW_TemplatedSendDto();
            email.templateKey = 'PW_Shift_Confirmation';
            email.mergeValues = new Map<String, String>{ 'manageLink' => null };
            PW_AssignmentNotices.NoticeJob job = new PW_AssignmentNotices.NoticeJob(
                new List<PW_TemplatedSendDto>{ email },
                new Set<Id>()
            );

            Test.startTest();
            job.execute(null);
            Test.stopTest();

            Assert.isTrue(
                email.mergeValues.get('manageLink').endsWith('/#/schedule'),
                'the link is filled before sending'
            );
            Assert.isNotNull(PW_AssignmentBooking.waitlistsOn(), 'the setting is read');
        }
    }

    private static PW_AssignmentRatingDto rating(Id assignmentId, Integer stars) {
        PW_AssignmentRatingDto dto = new PW_AssignmentRatingDto();
        dto.assignmentId = assignmentId;
        dto.rating = stars;
        dto.note = 'Great with new people';
        return dto;
    }

    /**
     * Runs one service operation so labelOf can catch its error.
     */
    private class Runner implements Callable {
        private final Object input;
        private final Object extra;

        Runner(Object input, Object extra) {
            this.input = input;
            this.extra = extra;
        }

        /**
         * Calls the operation the action names.
         * @param action the operation name
         * @param args not used
         * @return the operation answer
         */
        public Object call(String action, Map<String, Object> args) {
            switch on action {
                when 'assign' {
                    return service().assignPeople((PW_AssignRequestDto) input);
                }
                when 'cancel' {
                    return service().cancelAssignments((PW_CancelRequestDto) input);
                }
                when 'roster' {
                    return service().listShiftRoster((Id) input);
                }
                when 'schedule' {
                    return service().listPersonSchedule((Id) input, (PW_DateRangeDto) extra);
                }
                when else {
                    return service().rateAssignments((List<PW_AssignmentRatingDto>) input);
                }
            }
        }
    }

    /**
     * Stands in for Eligibility, Messaging, and Waitlist: everyone is eligible unless blocked, and
     * sends and promotions are recorded.
     */
    private class Doubles implements PW_IEligibilityChecksService, PW_IMessagingSendsService, PW_IWaitlistCoreService {
        final Map<Id, String> blocked = new Map<Id, String>();
        final List<PW_TemplatedSendDto> sent = new List<PW_TemplatedSendDto>();
        final List<Id> promoted = new List<Id>();

        /**
         * Makes a person not eligible.
         * @param contactId the person
         * @param code the reason code
         */
        void block(Id contactId, String code) {
            blocked.put(contactId, code);
        }

        /**
         * Everyone is eligible unless blocked.
         * @param contactIds the people
         * @param shiftIds the shifts
         * @return one answer per person
         */
        public List<PW_EligibilityResultDto> checkEligibility(List<Id> contactIds, List<Id> shiftIds) {
            List<PW_EligibilityResultDto> answers = new List<PW_EligibilityResultDto>();
            for (Id contactId : contactIds) {
                PW_EligibilityResultDto answer = new PW_EligibilityResultDto();
                answer.contactId = contactId;
                answer.shiftId = shiftIds[0];
                answer.eligible = !blocked.containsKey(contactId);
                answer.reasons = new List<PW_EligibilityReasonDto>();
                if (blocked.containsKey(contactId)) {
                    PW_EligibilityReasonDto reason = new PW_EligibilityReasonDto();
                    reason.code = blocked.get(contactId);
                    reason.blocking = true;
                    answer.reasons.add(reason);
                }
                answers.add(answer);
            }
            return answers;
        }
        /**
         * Not used.
         * @param contactIds not used
         * @param roleIds not used
         * @return null
         */
        public List<PW_EligibilityResultDto> checkRoleClearance(List<Id> contactIds, List<Id> roleIds) {
            return null;
        }
        /**
         * Not used.
         * @param identity not used
         * @param shiftIds not used
         * @return null
         */
        public List<PW_EligibilityResultDto> checkMyEligibility(PW_Identity identity, List<Id> shiftIds) {
            return null;
        }
        /**
         * Records the emails.
         * @param sends the emails
         * @return no results
         */
        public List<PW_RecordResultDto> sendTemplated(List<PW_TemplatedSendDto> sends) {
            sent.addAll(sends);
            return new List<PW_RecordResultDto>();
        }
        /**
         * Not used.
         * @param query not used
         * @return null
         */
        public PW_AudiencePreviewDto previewAudience(PW_AudienceQueryDto query) {
            return null;
        }
        /**
         * Not used.
         * @param draft not used
         * @return null
         */
        public PW_SendResultDto sendMessage(PW_MessageDraftDto draft) {
            return null;
        }
        /**
         * Not used.
         * @param batchId not used
         * @return null
         */
        public Integer stopSend(Id batchId) {
            return null;
        }
        /**
         * Not used.
         * @return null
         */
        public List<PW_PendingSendDto> listPendingSends() {
            return null;
        }
        /**
         * Not used.
         * @param asOf not used
         * @return null
         */
        public Integer releaseHeldSends(Datetime asOf) {
            return null;
        }
        /**
         * Not used.
         * @param asOf not used
         * @return null
         */
        public Integer sendReminders(Datetime asOf) {
            return null;
        }
        /**
         * Records the shifts to fill.
         * @param shiftIds the shifts
         * @return no results
         */
        public List<PW_PromotionResultDto> promoteNext(List<Id> shiftIds) {
            promoted.addAll(shiftIds);
            return new List<PW_PromotionResultDto>();
        }
        /**
         * Not used.
         * @param shiftId not used
         * @return null
         */
        public List<PW_WaitlistEntryDto> listWaitlist(Id shiftId) {
            return null;
        }
        /**
         * Not used.
         * @param assignmentIds not used
         * @return null
         */
        public List<PW_PromotionResultDto> promoteManually(List<Id> assignmentIds) {
            return null;
        }
        /**
         * Not used.
         * @param shiftId not used
         * @param orderedAssignmentIds not used
         * @return null
         */
        public List<PW_WaitlistEntryDto> reorderWaitlist(Id shiftId, List<Id> orderedAssignmentIds) {
            return null;
        }
        /**
         * Not used.
         * @param identity not used
         * @param shiftId not used
         * @return null
         */
        public PW_MyWaitlistPlaceDto getMyWaitlistPlace(PW_Identity identity, Id shiftId) {
            return null;
        }
    }
}
