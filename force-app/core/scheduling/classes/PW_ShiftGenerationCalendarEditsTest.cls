/**
 * Tests bulk edit, copy, and the two cancels of the Calendar part of the ShiftGeneration service
 * against the SHF-003 scenarios in score/acceptance/shf.feature. Messaging and Waitlist are
 * replaced by a recording double. Every record comes from PW_TestDataFactory.
 */
@IsTest(
    testFor='ApexClass:PW_ShiftGenerationCalendarService, ApexClass:PW_ShiftGenerationCalendarChange, ApexClass:PW_ShiftGenerationCalendarCopy, ApexClass:PW_ShiftGenerationCalendarCancel, ApexClass:PW_ShiftGenerationCalendarNotices'
)
private class PW_ShiftGenerationCalendarEditsTest {
    private static Recorder recorder;

    private static User coordinator() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
    }

    private static PW_IShiftGenerationCalendarService service() {
        recorder = new Recorder();
        PW_ServiceRegistry.setOverride('PW_MessagingSendsService', recorder);
        PW_ServiceRegistry.setOverride('PW_WaitlistCoreService', recorder);
        return PW_ShiftGenerationServices.calendar();
    }

    private static Datetime at(Date day, Integer hour) {
        return Datetime.newInstance(day, Time.newInstance(hour, 0, 0, 0));
    }

    private static PW_TestDataFactoryScheduling.ShiftBuilder shiftAt(Id roleId, Date day) {
        return PW_TestDataFactoryScheduling.shift()
            .withRole(roleId)
            .withCapacity(6)
            .withStart(at(day, 9))
            .withEnd(at(day, 12));
    }

    private static List<PW_Assignment__c> book(Id shiftId, Integer people) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Contact person : PW_TestDataFactory.createContacts(people)) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Assignment__c.PW_Shift__c => shiftId,
                    PW_Assignment__c.PW_Contact__c => person.Id
                }
            );
        }
        return PW_TestDataFactoryScheduling.assignment().insertRows(rows);
    }

    private static void bookEach(List<PW_Shift__c> shifts, Integer perShift) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Integer index = 0; index < shifts.size() * perShift; index++) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Assignment__c.PW_Shift__c => shifts[Math.mod(index, shifts.size())].Id
                }
            );
        }
        PW_TestDataFactoryScheduling.assignment().insertRows(rows);
    }

    private static List<Id> idsOf(List<SObject> records) {
        return new List<Id>(new Map<Id, SObject>(records).keySet());
    }

    private static String refusalOf(PW_ShiftChangeDto change) {
        try {
            service().updateShifts(change);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    private static String refusalOf(PW_CopyShiftsRequestDto request) {
        try {
            service().copyShifts(request);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    private static String refusalOf(PW_CancelDayRequestDto request) {
        try {
            service().cancelLocationDay(request);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    private static PW_ShiftChangeDto changeOf(List<Id> shiftIds) {
        PW_ShiftChangeDto change = new PW_ShiftChangeDto();
        change.shiftIds = shiftIds;
        return change;
    }

    private static PW_CopyShiftsRequestDto copyOf(List<Id> shiftIds, Integer copies) {
        PW_CopyShiftsRequestDto request = new PW_CopyShiftsRequestDto();
        request.sourceShiftIds = shiftIds;
        request.offsetDays = 7;
        request.copies = copies;
        return request;
    }

    private static PW_CancelShiftsRequestDto cancelOf(List<Id> shiftIds, String reason) {
        PW_CancelShiftsRequestDto request = new PW_CancelShiftsRequestDto();
        request.shiftIds = shiftIds;
        request.reason = reason;
        request.offerAlternatives = false;
        return request;
    }

    private static PW_CancelDayRequestDto closeOf(Id locationId, Date day) {
        PW_CancelDayRequestDto request = new PW_CancelDayRequestDto();
        request.locationId = locationId;
        request.day = day;
        request.reason = 'Ice storm';
        return request;
    }

    @IsTest
    static void changeTimePlaceAndCapacityForManyShiftsAtOnce() {
        User runner = coordinator();
        System.runAs(runner) {
            Date day = Date.today().addDays(8);
            PW_Location__c main = PW_TestDataFactoryPrograms.location().put('Name', 'Main Warehouse').insertOne();
            PW_Location__c north = PW_TestDataFactoryPrograms.location().put('Name', 'North Warehouse').insertOne();
            PW_Role__c role = PW_TestDataFactoryPrograms.role().put('Name', 'Sorter').insertOne();
            List<PW_Shift__c> shifts = shiftAt(role.Id, day)
                .put('PW_Location__c', main.Id)
                .put('PW_Visibility__c', 'Public')
                .insertMany(3);
            PW_Assignment__c ana = book(shifts[0].Id, 1)[0];
            PW_ShiftChangeDto change = changeOf(idsOf(shifts));
            change.moveMinutes = 60;
            change.capacity = 8;
            change.locationId = north.Id;

            List<PW_ShiftViewDto> views = service().updateShifts(change);

            Assert.areEqual(3, views.size(), 'Three shifts changed');
            Datetime ten = at(day, 10);
            Datetime one = at(day, 13);
            Assert.areEqual(
                3,
                [
                    SELECT COUNT()
                    FROM PW_Shift__c
                    WHERE
                        PW_Start__c = :ten
                        AND PW_End__c = :one
                        AND PW_Capacity__c = 8
                        AND PW_Location__c = :north.Id
                        AND PW_Role__c = :role.Id
                        AND PW_Visibility__c = 'Public'
                    WITH USER_MODE
                ],
                'Each shift runs 10:00 to 13:00 with 8 people at North Warehouse, same role and visibility'
            );
            Assert.areEqual('North Warehouse', views[0].locationName, 'The views name the new place');
            Assert.areEqual(1, recorder.sends.size(), 'One email for Ana');
            Assert.areEqual('PW_Shift_Changed', recorder.sends[0].templateKey, 'A Shift changed email');
            Assert.areEqual(ana.PW_Contact__c, recorder.sends[0].contactId, 'It goes to Ana');
            Assert.areEqual(new Set<Id>(idsOf(shifts)), recorder.promoted, 'The raised shifts fill from the waitlist');
        }
    }

    @IsTest
    static void updateShiftsIsRefusedBelowThePeopleBooked() {
        User runner = coordinator();
        System.runAs(runner) {
            PW_Shift__c satSort = shiftAt(PW_TestDataFactoryPrograms.role().insertOne().Id, Date.today().addDays(3))
                .insertOne();
            book(satSort.Id, 5);
            PW_ShiftChangeDto change = changeOf(new List<Id>{ satSort.Id });
            change.capacity = 4;

            Assert.areEqual(
                'PW_Error_Shf_Capacity_Below_Filled',
                refusalOf(change),
                'Fewer spots than people is refused'
            );
            Assert.areEqual(
                6,
                [SELECT PW_Capacity__c FROM PW_Shift__c WHERE Id = :satSort.Id WITH USER_MODE].PW_Capacity__c,
                'People Needed stays 6'
            );
        }
    }

    @IsTest
    static void aDropInShiftHasNoLimitAndIsNeverFull() {
        System.runAs(coordinator()) {
            PW_Role__c role = PW_TestDataFactoryPrograms.role().insertOne();
            PW_ShiftDraftDto draft = new PW_ShiftDraftDto();
            draft.roleId = role.Id;
            draft.startsAt = at(Date.today().addDays(5), 9);
            draft.endsAt = at(Date.today().addDays(5), 12);
            draft.capacity = 0;
            draft.openEnded = true;
            draft.visibility = 'Public';

            PW_ShiftViewDto view = service().createShift(draft);

            Assert.isTrue(view.openEnded, 'The view says drop-in');
            Assert.areEqual(0, view.capacity, 'People Needed 0');
            Assert.areEqual(0, view.openSpots, 'Open spots 0: shown as no limit');
            PW_Shift__c saved = [
                SELECT PW_Open_Ended__c, PW_Capacity__c
                FROM PW_Shift__c
                WHERE Id = :view.shiftId
                WITH USER_MODE
            ];
            Assert.isTrue(saved.PW_Open_Ended__c, 'Saved Open-Ended');
            Assert.areEqual(0, saved.PW_Capacity__c, 'with People Needed 0');
        }
    }

    @IsTest
    static void bulkChangeMakesShiftsDropInsAndGivesThemALimitAgain() {
        System.runAs(coordinator()) {
            PW_Shift__c satSort = shiftAt(PW_TestDataFactoryPrograms.role().insertOne().Id, Date.today().addDays(3))
                .insertOne();
            book(satSort.Id, 3);
            PW_ShiftChangeDto dropIn = changeOf(new List<Id>{ satSort.Id });
            dropIn.openEnded = true;

            PW_ShiftViewDto view = service().updateShifts(dropIn)[0];

            Assert.isTrue(view.openEnded, 'Now a drop-in');
            Assert.areEqual(0, view.capacity, 'with People Needed 0');
            Assert.areEqual(new Set<Id>{ satSort.Id }, recorder.promoted, 'Its waitlist is handed on');

            PW_ShiftChangeDto tooFew = changeOf(new List<Id>{ satSort.Id });
            tooFew.openEnded = false;
            tooFew.capacity = 2;
            Assert.areEqual(
                'PW_Error_Shf_Capacity_Below_Filled',
                refusalOf(tooFew),
                'A limit below the people booked is refused'
            );
            PW_ShiftChangeDto noNumber = changeOf(new List<Id>{ satSort.Id });
            noNumber.openEnded = false;
            Assert.areEqual(
                'PW_Error_Shf_Capacity_Below_Filled',
                refusalOf(noNumber),
                'A limit needs a number at least the people booked'
            );

            PW_ShiftChangeDto limited = changeOf(new List<Id>{ satSort.Id });
            limited.openEnded = false;
            limited.capacity = 5;
            view = service().updateShifts(limited)[0];

            Assert.isFalse(view.openEnded, 'A limit again');
            Assert.areEqual(5, view.capacity, 'of 5');
            Assert.areEqual(2, view.openSpots, 'with 2 spots left');
            Assert.isTrue(recorder.promoted.isEmpty(), 'Giving a limit fills nobody from the waitlist');
        }
    }

    @IsTest
    static void updateShiftsIsRefusedForANegativeLengthOrBadInput() {
        User runner = coordinator();
        System.runAs(runner) {
            PW_Shift__c satSort = shiftAt(PW_TestDataFactoryPrograms.role().insertOne().Id, Date.today().addDays(3))
                .insertOne();
            PW_ShiftChangeDto shorter = changeOf(new List<Id>{ satSort.Id });
            shorter.newDurationMinutes = -30;
            PW_ShiftChangeDto nobody = changeOf(new List<Id>{ satSort.Id });
            nobody.capacity = 0;
            PW_ShiftChangeDto badPlace = changeOf(new List<Id>{ satSort.Id });
            badPlace.locationId = satSort.Id;

            Assert.areEqual('PW_Error_Shf_Ends_Before_Start', refusalOf(shorter), 'A negative length is refused');
            Assert.areEqual('PW_Error_Validation', refusalOf(nobody), 'Nobody needed is refused');
            Assert.areEqual('PW_Error_Validation', refusalOf(badPlace), 'A place that is not a location is refused');
            Assert.areEqual('PW_Error_Validation', refusalOf(changeOf(new List<Id>())), 'No shifts is refused');
            Assert.areEqual(
                'PW_Error_Validation',
                refusalOf(changeOf(new List<Id>{ runner.Id })),
                'An id that is not a shift is refused'
            );
            Assert.areEqual(
                at(Date.today().addDays(3), 12),
                [SELECT PW_End__c FROM PW_Shift__c WITH USER_MODE].PW_End__c,
                'The shift still ends at 12:00'
            );
        }
    }

    @IsTest
    static void editsAreRefusedForMoreThan200Shifts() {
        User runner = coordinator();
        System.runAs(runner) {
            List<Id> shiftIds = idsOf(PW_TestDataFactoryScheduling.shift().insertMany(201));
            PW_ShiftChangeDto change = changeOf(shiftIds);
            change.moveMinutes = 60;

            Assert.areEqual('PW_Error_Too_Many', refusalOf(change), 'Moving 201 shifts is refused');
            Assert.areEqual('PW_Error_Too_Many', refusalOf(copyOf(shiftIds, 1)), 'Copying 201 shifts is refused');
            try {
                service().cancelShifts(cancelOf(shiftIds, 'Snow'));
                Assert.fail('Cancelling 201 shifts is refused');
            } catch (PW_Exception error) {
                Assert.areEqual('PW_Error_Too_Many', error.getLabelKey(), 'Cancelling 201 shifts is refused');
            }
            Assert.areEqual(
                0,
                [SELECT COUNT() FROM PW_Shift__c WHERE PW_Status__c = 'Cancelled' WITH USER_MODE],
                'No shift is cancelled'
            );
            Assert.isTrue(recorder.sends.isEmpty(), 'No email is queued');
        }
    }

    @IsTest
    static void change200ShiftsInOneCall() {
        User runner = coordinator();
        System.runAs(runner) {
            List<PW_Shift__c> shifts = shiftAt(
                    PW_TestDataFactoryPrograms.role().insertOne().Id,
                    Date.today().addDays(35)
                )
                .insertMany(200);
            bookEach(shifts, 1);
            PW_ShiftChangeDto change = changeOf(idsOf(shifts));
            change.capacity = 10;
            PW_IShiftGenerationCalendarService calendar = service();

            Test.startTest();
            calendar.updateShifts(change);
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            Test.stopTest();

            Assert.areEqual(
                200,
                [SELECT COUNT() FROM PW_Shift__c WHERE PW_Capacity__c = 10 WITH USER_MODE],
                'Every shift needs 10'
            );
            Assert.isTrue(queries <= 4, 'Within 4 SOQL queries: ' + queries);
            Assert.isTrue(statements <= 2, 'Within 2 DML statements: ' + statements);
            Assert.isTrue(cpu <= 2500, 'Within 2500 ms of CPU: ' + cpu);
        }
    }

    @IsTest
    static void copyShiftsToNewDates() {
        User runner = coordinator();
        System.runAs(runner) {
            Date saturday = Date.today().addDays(3);
            PW_Location__c main = PW_TestDataFactoryPrograms.location().insertOne();
            PW_Role__c role = PW_TestDataFactoryPrograms.role().insertOne();
            List<PW_Shift__c> sources = new List<PW_Shift__c>{
                shiftAt(role.Id, saturday).put('PW_Location__c', main.Id).insertOne(),
                shiftAt(role.Id, saturday.addDays(1)).put('PW_Location__c', main.Id).insertOne(),
                shiftAt(role.Id, saturday.addDays(2))
                    .withStart(at(saturday.addDays(2), 13))
                    .withEnd(at(saturday.addDays(2), 16))
                    .insertOne()
            };
            bookEach(sources, 2);

            List<PW_ShiftViewDto> views = service().copyShifts(copyOf(idsOf(sources), 2));

            Assert.areEqual(6, views.size(), 'Six new shifts');
            Set<Datetime> starts = new Set<Datetime>();
            for (PW_ShiftViewDto view : views) {
                starts.add(view.startsAt);
                Assert.areEqual(0, view.filled, 'Nobody is copied');
                Assert.areEqual(6, view.capacity, 'People Needed is kept');
                Assert.areEqual('Open', view.status, 'Copies are Open');
                Assert.areEqual(role.Id, view.roleId, 'The role is kept');
            }
            Assert.isTrue(starts.contains(at(saturday.addDays(7), 9)), 'One week later at 9:00');
            Assert.isTrue(starts.contains(at(saturday.addDays(16), 13)), 'Two weeks later at 13:00');
            Assert.areEqual(6, [SELECT COUNT() FROM PW_Assignment__c WITH USER_MODE], 'No assignment is copied');
        }
    }

    @IsTest
    static void aCopyThatLandsOnAClosedDateIsNotMade() {
        User runner = coordinator();
        System.runAs(runner) {
            Date saturday = Date.today().addDays(3);
            PW_Location__c main = PW_TestDataFactoryPrograms.location().insertOne();
            PW_Shift__c source = shiftAt(PW_TestDataFactoryPrograms.role().insertOne().Id, saturday)
                .put('PW_Location__c', main.Id)
                .insertOne();
            PW_TestDataFactoryPrograms.closedDate()
                .put('PW_Location__c', main.Id)
                .put('PW_Date__c', saturday.addDays(7))
                .insertOne();

            List<PW_ShiftViewDto> views = service().copyShifts(copyOf(new List<Id>{ source.Id }, 2));

            Assert.areEqual(1, views.size(), 'Only one copy is made');
            Assert.areEqual(at(saturday.addDays(14), 9), views[0].startsAt, 'Two Saturdays from now');
        }
    }

    @IsTest
    static void copyShiftsIsRefusedWhenItWouldMakeTooManyOrIsIncomplete() {
        User runner = coordinator();
        System.runAs(runner) {
            List<Id> shiftIds = idsOf(PW_TestDataFactoryScheduling.shift().insertMany(10));
            PW_CopyShiftsRequestDto noOffset = copyOf(shiftIds, 1);
            noOffset.offsetDays = 0;

            Assert.areEqual('PW_Error_Shf_Too_Many_Shifts', refusalOf(copyOf(shiftIds, 51)), '510 shifts is too many');
            Assert.areEqual('PW_Error_Validation', refusalOf(noOffset), 'A copy needs an offset');
            Assert.areEqual(10, [SELECT COUNT() FROM PW_Shift__c WITH USER_MODE], 'No shift is created');
        }
    }

    @IsTest
    static void copy200ShiftsInOneCall() {
        User runner = coordinator();
        System.runAs(runner) {
            List<Id> shiftIds = idsOf(
                shiftAt(PW_TestDataFactoryPrograms.role().insertOne().Id, Date.today().addDays(2)).insertMany(200)
            );
            PW_IShiftGenerationCalendarService calendar = service();

            Test.startTest();
            List<PW_ShiftViewDto> views = calendar.copyShifts(copyOf(shiftIds, 1));
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            Test.stopTest();

            Assert.areEqual(200, views.size(), '200 new shifts');
            Assert.isTrue(queries <= 3, 'Within 3 SOQL queries: ' + queries);
            Assert.isTrue(statements <= 1, 'Within 1 DML statement: ' + statements);
            Assert.isTrue(cpu <= 2500, 'Within 2500 ms of CPU: ' + cpu);
        }
    }

    @IsTest
    static void cancelShiftsTellEveryoneAndOfferOpenShifts() {
        User runner = coordinator();
        System.runAs(runner) {
            PW_Role__c sorter = PW_TestDataFactoryPrograms.role().put('Name', 'Sorter').insertOne();
            PW_Shift__c satSort = shiftAt(sorter.Id, Date.today().addDays(3)).insertOne();
            PW_Shift__c sunSort = shiftAt(sorter.Id, Date.today().addDays(4)).insertOne();
            List<PW_Assignment__c> booked = book(satSort.Id, 2);
            PW_TestDataFactoryScheduling.assignment().withShift(satSort.Id).withStatus('Cancelled').insertOne();
            PW_CancelShiftsRequestDto request = cancelOf(new List<Id>{ satSort.Id }, 'The truck broke down.');
            request.offerAlternatives = true;

            PW_CancelOutcomeDto outcome = service().cancelShifts(request);

            PW_Shift__c saved = [
                SELECT PW_Status__c, PW_Cancel_Reason__c
                FROM PW_Shift__c
                WHERE Id = :satSort.Id
                WITH USER_MODE
            ];
            Assert.areEqual('Cancelled', saved.PW_Status__c, 'Sat Sort is cancelled');
            Assert.areEqual('The truck broke down.', saved.PW_Cancel_Reason__c, 'The reason is saved');
            Assert.areEqual(
                2,
                [
                    SELECT COUNT()
                    FROM PW_Assignment__c
                    WHERE
                        Id IN :booked
                        AND PW_Status__c = 'Cancelled'
                        AND PW_Cancelled_On__c != NULL
                        AND PW_Cancel_Reason__c = 'The truck broke down.'
                    WITH USER_MODE
                ],
                'Both bookings are cancelled with the reason and the time'
            );
            Assert.areEqual(2, recorder.sends.size(), 'Ana and Ben are told, not Cara');
            Assert.areEqual('PW_Shift_Cancelled', recorder.sends[0].templateKey, 'A Shift cancelled email');
            Assert.isTrue(
                recorder.sends[0].mergeValues.get('findLink').contains(sunSort.Id),
                'The email offers Sun Sort'
            );
            Assert.areEqual(1, outcome.shiftsCancelled, 'One shift cancelled');
            Assert.areEqual(0, outcome.eventsCancelled, 'No event cancelled');
            Assert.areEqual(2, outcome.peopleNotified, 'Two people told');
            Assert.areEqual(0, outcome.attendeesNotified, 'No attendee told');
        }
    }

    @IsTest
    static void cancelShiftsWithoutOfferingOtherShifts() {
        User runner = coordinator();
        System.runAs(runner) {
            PW_Role__c sorter = PW_TestDataFactoryPrograms.role().insertOne();
            PW_Shift__c satSort = shiftAt(sorter.Id, Date.today().addDays(3)).insertOne();
            PW_Shift__c sunSort = shiftAt(sorter.Id, Date.today().addDays(4)).insertOne();
            book(satSort.Id, 1);

            service().cancelShifts(cancelOf(new List<Id>{ satSort.Id }, 'Snow'));

            Assert.areEqual(1, recorder.sends.size(), 'Ana is told');
            Assert.isFalse(
                recorder.sends[0].mergeValues.get('findLink').contains(sunSort.Id),
                'No other shift is offered'
            );
            Assert.areEqual('Snow', recorder.sends[0].mergeValues.get('reason'), 'The email gives the reason');
        }
    }

    @IsTest
    static void cancel200ShiftsInOneCall() {
        User runner = coordinator();
        System.runAs(runner) {
            List<PW_Shift__c> shifts = shiftAt(
                    PW_TestDataFactoryPrograms.role().insertOne().Id,
                    Date.today().addDays(8)
                )
                .insertMany(200);
            bookEach(shifts, 1);
            PW_IShiftGenerationCalendarService calendar = service();

            Test.startTest();
            PW_CancelOutcomeDto outcome = calendar.cancelShifts(cancelOf(idsOf(shifts), 'Building closed'));
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            Test.stopTest();

            Assert.areEqual(200, outcome.shiftsCancelled, '200 shifts cancelled');
            Assert.areEqual(
                200,
                [SELECT COUNT() FROM PW_Assignment__c WHERE PW_Status__c = 'Cancelled' WITH USER_MODE],
                '200 bookings cancelled'
            );
            Assert.areEqual(200, recorder.sends.size(), '200 emails');
            Assert.isTrue(queries <= 6, 'Within 6 SOQL queries: ' + queries);
            Assert.isTrue(statements <= 3, 'Within 3 DML statements: ' + statements);
            Assert.isTrue(cpu <= 4000, 'Within 4000 ms of CPU: ' + cpu);
        }
    }

    @IsTest
    static void closeALocationForADayAndTellEveryone() {
        User runner = coordinator();
        System.runAs(runner) {
            Date saturday = Date.today().addDays(3);
            PW_Location__c main = PW_TestDataFactoryPrograms.location().put('Name', 'Main Warehouse').insertOne();
            PW_Location__c north = PW_TestDataFactoryPrograms.location().insertOne();
            PW_Role__c role = PW_TestDataFactoryPrograms.role().insertOne();
            List<PW_Shift__c> closing = shiftAt(role.Id, saturday).put('PW_Location__c', main.Id).insertMany(2);
            book(closing[0].Id, 2);
            book(closing[1].Id, 1);
            PW_Shift__c northShift = shiftAt(role.Id, saturday).put('PW_Location__c', north.Id).insertOne();
            PW_Shift__c sundayShift = shiftAt(role.Id, saturday.addDays(1)).put('PW_Location__c', main.Id).insertOne();
            book(northShift.Id, 1);
            book(sundayShift.Id, 1);
            PW_Event__c openHouse = PW_TestDataFactoryEvents.event()
                .put('PW_Location__c', main.Id)
                .put('PW_Status__c', 'Published')
                .put('PW_Start__c', at(saturday, 10))
                .put('PW_End__c', at(saturday, 14))
                .insertOne();
            List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
            for (Contact person : PW_TestDataFactory.createContacts(2)) {
                rows.add(
                    new Map<SObjectField, Object>{
                        PW_Registration__c.PW_Event__c => openHouse.Id,
                        PW_Registration__c.PW_Registrant__c => person.Id
                    }
                );
            }
            PW_TestDataFactoryEvents.registration().insertRows(rows);

            PW_CancelOutcomeDto outcome = service().cancelLocationDay(closeOf(main.Id, saturday));

            Assert.areEqual(2, outcome.shiftsCancelled, 'Both Saturday shifts at Main');
            Assert.areEqual(1, outcome.eventsCancelled, 'The Open House');
            Assert.areEqual(3, outcome.peopleNotified, 'Three people booked');
            Assert.areEqual(2, outcome.attendeesNotified, 'Two registrants');
            Assert.areEqual(5, recorder.sends.size(), 'Five emails');
            Assert.areEqual('PW_Location_Closed', recorder.sends[0].templateKey, 'Location closed emails');
            Assert.areEqual(
                'Cancelled',
                [SELECT PW_Status__c FROM PW_Event__c WHERE Id = :openHouse.Id WITH USER_MODE].PW_Status__c,
                'The event is cancelled'
            );
            Assert.areEqual(
                2,
                [SELECT COUNT() FROM PW_Registration__c WHERE PW_Status__c = 'Cancelled' WITH USER_MODE],
                'Both registrations are cancelled'
            );
            Assert.areEqual(
                3,
                [SELECT COUNT() FROM PW_Assignment__c WHERE PW_Status__c = 'Cancelled' WITH USER_MODE],
                'Three bookings are cancelled'
            );
            Assert.areEqual(
                2,
                [
                    SELECT COUNT()
                    FROM PW_Shift__c
                    WHERE Id IN (:northShift.Id, :sundayShift.Id) AND PW_Status__c = 'Open'
                    WITH USER_MODE
                ],
                'The North and Sunday shifts are unchanged'
            );
        }
    }

    @IsTest
    static void closingALocationIsRefusedWhenItIsGoneOrHasNoReason() {
        User runner = coordinator();
        System.runAs(runner) {
            Date saturday = Date.today().addDays(3);
            PW_Location__c main = PW_TestDataFactoryPrograms.location().insertOne();
            PW_Location__c old = PW_TestDataFactoryPrograms.location().insertOne();
            shiftAt(PW_TestDataFactoryPrograms.role().insertOne().Id, saturday)
                .put('PW_Location__c', main.Id)
                .insertOne();
            delete old;
            PW_CancelDayRequestDto noReason = closeOf(main.Id, saturday);
            noReason.reason = ' ';

            Assert.areEqual(
                'PW_Error_Not_Found',
                refusalOf(closeOf(old.Id, saturday)),
                'A deleted location is refused'
            );
            Assert.areEqual('PW_Error_Validation', refusalOf(noReason), 'A close needs a reason');
            Assert.areEqual(
                0,
                [SELECT COUNT() FROM PW_Shift__c WHERE PW_Status__c = 'Cancelled' WITH USER_MODE],
                'No shift is cancelled'
            );
        }
    }

    @IsTest
    static void closeALocationWith200PeopleBooked() {
        User runner = coordinator();
        System.runAs(runner) {
            Date saturday = Date.today().addDays(3);
            PW_Location__c main = PW_TestDataFactoryPrograms.location().insertOne();
            List<PW_Shift__c> shifts = shiftAt(PW_TestDataFactoryPrograms.role().insertOne().Id, saturday)
                .put('PW_Location__c', main.Id)
                .insertMany(10);
            bookEach(shifts, 20);
            PW_IShiftGenerationCalendarService calendar = service();

            Test.startTest();
            PW_CancelOutcomeDto outcome = calendar.cancelLocationDay(closeOf(main.Id, saturday));
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            Test.stopTest();

            Assert.areEqual(10, outcome.shiftsCancelled, 'All 10 shifts');
            Assert.areEqual(200, outcome.peopleNotified, 'All 200 people');
            Assert.areEqual(200, recorder.sends.size(), '200 emails');
            Assert.isTrue(queries <= 8, 'Within 8 SOQL queries: ' + queries);
            Assert.isTrue(statements <= 4, 'Within 4 DML statements: ' + statements);
            Assert.isTrue(cpu <= 6000, 'Within 6000 ms of CPU: ' + cpu);
        }
    }

    /**
     * Stands in for Messaging and Waitlist: records the sends and the shifts promoted.
     */
    private class Recorder implements PW_IMessagingSendsService, PW_IWaitlistCoreService {
        private final List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
        private final Set<Id> promoted = new Set<Id>();

        /**
         * Records the sends.
         * @param sends the argument
         * @return an empty answer
         */
        public List<PW_RecordResultDto> sendTemplated(List<PW_TemplatedSendDto> sends) {
            this.sends.addAll(sends);
            return new List<PW_RecordResultDto>();
        }

        /**
         * Not used.
         * @param asOf the argument
         * @return an empty answer
         */
        public Integer releaseHeldSends(Datetime asOf) {
            return 0;
        }

        /**
         * Records the shifts promoted.
         * @param shiftIds the argument
         * @return an empty answer
         */
        public List<PW_PromotionResultDto> promoteNext(List<Id> shiftIds) {
            promoted.addAll(shiftIds);
            return new List<PW_PromotionResultDto>();
        }

        /**
         * Not used.
         * @param shiftId the argument
         * @return an empty answer
         */
        public List<PW_WaitlistEntryDto> listWaitlist(Id shiftId) {
            return new List<PW_WaitlistEntryDto>();
        }

        /**
         * Not used.
         * @param assignmentIds the argument
         * @return an empty answer
         */
        public List<PW_PromotionResultDto> promoteManually(List<Id> assignmentIds) {
            return new List<PW_PromotionResultDto>();
        }

        /**
         * Not used.
         * @param shiftId the argument
         * @param orderedAssignmentIds the argument
         * @return an empty answer
         */
        public List<PW_WaitlistEntryDto> reorderWaitlist(Id shiftId, List<Id> orderedAssignmentIds) {
            return new List<PW_WaitlistEntryDto>();
        }

        /**
         * Not used.
         * @param identity the argument
         * @param shiftId the argument
         * @return an empty answer
         */
        public PW_MyWaitlistPlaceDto getMyWaitlistPlace(PW_Identity identity, Id shiftId) {
            return null;
        }
    }
}
