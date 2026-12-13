/**
 * SHF-008: tests of the Patterns part of the ShiftGeneration service written apart from the code by a
 * separate test writer, from the Patterns contract in score/contracts/shift-generation.yaml, the SHF-002
 * scenarios in score/acceptance/shf.feature, the SHF-002 test plan, and the Shift Pattern, Shift, Closed
 * Date, Location, and Event model. Programs are private, so the coordinator makes the program, role, and
 * event; locations and closed dates are read by all staff, so the admin makes them.
 */
@IsTest(testFor='ApexClass:PW_ShiftGenerationPatternsService, ApexClass:PW_ShiftGenerationPatternsSelector')
private class PW_ShiftGenerationPatternsSpecTest {
    private static final String CHICAGO = 'America/Chicago';

    private static User specCoordinator() {
        return PW_TestDataFactory.user().withPermissionSetGroup('PW_Coordinator').insertOne();
    }

    // The first Saturday after today.
    private static Date nextSaturday() {
        Date day = Date.today().addDays(1);
        while (Datetime.newInstance(day, Time.newInstance(12, 0, 0, 0)).format('E') != 'Sat') {
            day = day.addDays(1);
        }
        return day;
    }

    private static PW_Location__c warehouse() {
        return PW_TestDataFactoryPrograms.location()
            .put('Name', 'Main Warehouse')
            .put('PW_Time_Zone__c', CHICAGO)
            .insertOne();
    }

    private static void closeOn(Id locationId, Date day) {
        PW_TestDataFactoryPrograms.closedDate()
            .put('PW_Location__c', locationId)
            .put('PW_Date__c', day)
            .put('PW_Reason__c', 'Holiday')
            .insertOne();
    }

    // Food Rescue, Active, with the role Sorter at the location. Run as the coordinator.
    private static PW_Role__c sorter(Id locationId) {
        PW_Program__c program = PW_TestDataFactoryPrograms.program()
            .put('Name', 'Food Rescue')
            .put('PW_Status__c', 'Active')
            .insertOne();
        return PW_TestDataFactoryPrograms.role()
            .withProgram(program.Id)
            .put('Name', 'Sorter')
            .put('PW_Location__c', locationId)
            .insertOne();
    }

    private static PW_ShiftPatternDraftDto saturdays(Id roleId, Id locationId, Integer weeks) {
        PW_ShiftPatternDraftDto draft = new PW_ShiftPatternDraftDto();
        draft.roleId = roleId;
        draft.rule = 'FREQ=WEEKLY;BYDAY=SA';
        draft.startTime = '09:00';
        draft.durationMinutes = 180;
        draft.capacity = 6;
        draft.locationId = locationId;
        draft.startsOn = nextSaturday();
        draft.weeksAhead = weeks;
        draft.skipDates = new List<Date>();
        draft.visibility = 'Public';
        return draft;
    }

    private static String previewRefusal(PW_ShiftPatternDraftDto draft) {
        try {
            PW_ShiftGenerationServices.patterns().previewPattern(draft);
        } catch (PW_Exception e) {
            return e.getLabelKey();
        }
        return null;
    }

    private static String publishRefusal(PW_ShiftPatternDraftDto draft) {
        try {
            PW_ShiftGenerationServices.patterns().publishPattern(draft);
        } catch (PW_Exception e) {
            return e.getLabelKey();
        }
        return null;
    }

    private static String chicagoDay(Datetime value) {
        return value.format('yyyy-MM-dd', CHICAGO);
    }

    private static String asText(Date day) {
        return Datetime.newInstance(day, Time.newInstance(12, 0, 0, 0)).format('yyyy-MM-dd');
    }

    @IsTest
    static void previewShowsFourSaturdaysAndSkipsTheClosedOneWithinBudget() {
        PW_Location__c place = warehouse();
        closeOn(place.Id, nextSaturday().addDays(14));
        User coordinator = specCoordinator();
        List<PW_ShiftPreviewDto> previews;
        Integer queries;
        Integer statements;
        Integer cpu;
        System.runAs(coordinator) {
            PW_ShiftPatternDraftDto draft = saturdays(sorter(place.Id).Id, place.Id, 4);
            Test.startTest();
            previews = PW_ShiftGenerationServices.patterns().previewPattern(draft);
            queries = Limits.getQueries();
            statements = Limits.getDmlStatements();
            cpu = Limits.getCpuTime();
            Test.stopTest();
        }
        Assert.areEqual(4, previews.size(), 'One preview for each of the next 4 Saturdays');
        for (Integer i = 0; i < 4; i++) {
            PW_ShiftPreviewDto preview = previews[i];
            Assert.areEqual(asText(nextSaturday().addDays(7 * i)), chicagoDay(preview.startsAt), 'Saturday ' + i);
            Assert.areEqual('09:00', preview.startsAt.format('HH:mm', CHICAGO), 'Starts at 9:00 Chicago time');
            Assert.areEqual('12:00', preview.endsAt.format('HH:mm', CHICAGO), 'Ends at 12:00 Chicago time');
            Assert.areEqual(6, preview.capacity, 'Capacity 6');
            Assert.areEqual(i == 2, preview.skipped, 'Only the third Saturday is skipped');
        }
        Assert.isTrue(
            previews[2].skipReason != null && previews[2].skipReason.contains('Holiday'),
            'The skipReason names the closed date: ' + previews[2].skipReason
        );
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Shift__c], 'A preview saves no shift');
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Shift_Pattern__c], 'A preview saves no pattern');
        Assert.isTrue(queries <= 4, 'Within 4 SOQL queries, took ' + queries);
        Assert.areEqual(0, statements, 'A preview makes no DML');
        Assert.isTrue(cpu <= 2000, 'Within 2000 ms of CPU, took ' + cpu);
    }

    @IsTest
    static void previewRefusesABadRuleTooManyShiftsAndNoLengthOrPeople() {
        PW_Location__c place = warehouse();
        User coordinator = specCoordinator();
        System.runAs(coordinator) {
            Id roleId = sorter(place.Id).Id;
            PW_ShiftPatternDraftDto badRule = saturdays(roleId, place.Id, 4);
            badRule.rule = 'EVERY SOMETIMES';
            Assert.areEqual('PW_Error_Shf_Bad_Rule', previewRefusal(badRule), 'A rule that cannot be read');
            PW_ShiftPatternDraftDto daily = saturdays(roleId, place.Id, 104);
            daily.rule = 'FREQ=DAILY';
            Assert.areEqual('PW_Error_Shf_Too_Many_Shifts', previewRefusal(daily), 'Daily for 104 weeks');
            PW_ShiftPatternDraftDto empty = saturdays(roleId, place.Id, 4);
            empty.durationMinutes = 0;
            empty.capacity = 0;
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, previewRefusal(empty), 'No length and no people');
            PW_ShiftPatternDraftDto badTime = saturdays(roleId, place.Id, 4);
            badTime.startTime = '25:99';
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, previewRefusal(badTime), 'A start time that is not a time');
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, previewRefusal(null), 'A missing draft');
        }
    }

    @IsTest
    static void aScheduleOfExactlyTheShiftLimitIsAllowedAndOneMoreIsRefused() {
        PW_Location__c place = warehouse();
        User coordinator = specCoordinator();
        Integer allowed;
        String oneMore;
        String published;
        System.runAs(coordinator) {
            PW_ShiftPatternDraftDto draft = saturdays(sorter(place.Id).Id, place.Id, 104);
            draft.rule = 'FREQ=DAILY';
            draft.startsOn = Date.today().addDays(1);
            draft.endsOn = draft.startsOn.addDays(499);
            allowed = PW_ShiftGenerationServices.patterns().previewPattern(draft).size();
            draft.endsOn = draft.startsOn.addDays(500);
            oneMore = previewRefusal(draft);
            published = publishRefusal(draft);
        }
        Assert.areEqual(500, allowed, 'Exactly Most Shifts per Pattern Run (500 by default) is allowed');
        Assert.areEqual('PW_Error_Shf_Too_Many_Shifts', oneMore, 'One more than the limit is refused in preview');
        Assert.areEqual('PW_Error_Shf_Too_Many_Shifts', published, 'One more than the limit is refused on publish');
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Shift_Pattern__c], 'A refused publish saves no pattern');
    }

    @IsTest
    static void anEventIdThatIsNotAnEventIsRefusedAndNothingIsSaved() {
        PW_Location__c place = warehouse();
        User coordinator = specCoordinator();
        String previewed;
        String published;
        System.runAs(coordinator) {
            PW_ShiftPatternDraftDto draft = saturdays(sorter(place.Id).Id, place.Id, 2);
            draft.eventId = place.Id;
            previewed = previewRefusal(draft);
            published = publishRefusal(draft);
        }
        Assert.areEqual(PW_Exception.LABEL_VALIDATION, previewed, 'Preview refuses an eventId that is not an Event');
        Assert.areEqual(PW_Exception.LABEL_VALIDATION, published, 'Publish refuses an eventId that is not an Event');
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Shift_Pattern__c], 'No pattern is saved');
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Shift__c], 'No shift is saved');
    }

    @IsTest
    static void publishSavesThePatternAndMakesThreeShiftsAroundTheClosedDateWithinBudget() {
        PW_Location__c place = warehouse();
        closeOn(place.Id, nextSaturday().addDays(14));
        User coordinator = specCoordinator();
        PW_GenerationResultDto result;
        Integer queries;
        Integer statements;
        Integer cpu;
        Id roleId;
        System.runAs(coordinator) {
            roleId = sorter(place.Id).Id;
            PW_ShiftPatternDraftDto draft = saturdays(roleId, place.Id, 4);
            Test.startTest();
            result = PW_ShiftGenerationServices.patterns().publishPattern(draft);
            queries = Limits.getQueries();
            statements = Limits.getDmlStatements();
            cpu = Limits.getCpuTime();
            Test.stopTest();
        }
        PW_Shift_Pattern__c pattern = [
            SELECT
                PW_Recurrence_Rule__c,
                PW_Start_Time__c,
                PW_Duration_Minutes__c,
                PW_Capacity__c,
                PW_Starts_On__c,
                PW_Generate_Weeks_Ahead__c,
                PW_Location__c,
                PW_Active__c,
                PW_Generated_Through__c
            FROM PW_Shift_Pattern__c
            WHERE PW_Role__c = :roleId
        ];
        Assert.areEqual('FREQ=WEEKLY;BYDAY=SA', pattern.PW_Recurrence_Rule__c, 'The Repeat Rule is saved');
        Assert.areEqual(Time.newInstance(9, 0, 0, 0), pattern.PW_Start_Time__c, 'Start Time 9:00');
        Assert.areEqual(180, pattern.PW_Duration_Minutes__c, 'Length 180');
        Assert.areEqual(6, pattern.PW_Capacity__c, 'People Needed 6');
        Assert.areEqual(4, pattern.PW_Generate_Weeks_Ahead__c, 'Weeks Ahead 4');
        Assert.isTrue(pattern.PW_Active__c, 'The pattern is Active');
        Assert.areEqual(nextSaturday().addDays(21), pattern.PW_Generated_Through__c, 'Made through the 4th Saturday');
        assertPublishedShifts(pattern.Id, place.Id, result);
        Assert.isTrue(queries <= 5, 'Within 5 SOQL queries, took ' + queries);
        Assert.isTrue(statements <= 3, 'Within 3 DML statements, took ' + statements);
        Assert.isTrue(cpu <= 4000, 'Within 4000 ms of CPU, took ' + cpu);
    }

    private static void assertPublishedShifts(Id patternId, Id locationId, PW_GenerationResultDto result) {
        List<PW_Shift__c> shifts = [
            SELECT PW_Start__c, PW_Capacity__c, PW_Status__c, PW_Location__c, PW_Shift_Pattern__c
            FROM PW_Shift__c
            WHERE PW_Shift_Pattern__c = :patternId
            ORDER BY PW_Start__c
        ];
        Assert.areEqual(3, shifts.size(), 'Three shifts are made');
        String closed = asText(nextSaturday().addDays(14));
        for (PW_Shift__c shift : shifts) {
            Assert.areEqual(patternId, shift.PW_Shift_Pattern__c, 'Each shift is linked to the pattern');
            Assert.areEqual('Open', shift.PW_Status__c, 'Each shift is Open');
            Assert.areEqual(6, shift.PW_Capacity__c, 'Each shift needs 6 people');
            Assert.areEqual(locationId, shift.PW_Location__c, 'Each shift is at Main Warehouse');
            Assert.areNotEqual(closed, chicagoDay(shift.PW_Start__c), 'No shift on the closed date');
        }
        Assert.areEqual(patternId, result.patternId, 'The answer names the pattern');
        Assert.areEqual(3, result.created, 'created 3');
        Assert.areEqual(1, result.skipped, 'skipped 1');
        Assert.areEqual(shifts[0].Id, result.firstShiftId, 'firstShiftId is the next Saturday\'s shift');
        Assert.areEqual(asText(nextSaturday()), chicagoDay(shifts[0].PW_Start__c), 'The first shift is next Saturday');
    }

    @IsTest
    static void aScheduleForAnEventPutsTheEventOnThePatternAndEveryShift() {
        PW_Location__c place = warehouse();
        User coordinator = specCoordinator();
        Id eventId;
        Id withEvent;
        Id withoutEvent;
        System.runAs(coordinator) {
            PW_Role__c role = sorter(place.Id);
            Datetime opens = Datetime.newInstance(nextSaturday(), Time.newInstance(8, 0, 0, 0));
            eventId = PW_TestDataFactoryEvents.event()
                .withProgram(role.PW_Program__c)
                .withStatus('Published')
                .withStart(opens)
                .withEnd(opens.addDays(8))
                .put('Name', 'Spring Food Drive')
                .insertOne()
                .Id;
            PW_ShiftPatternDraftDto draft = saturdays(role.Id, place.Id, 2);
            draft.eventId = eventId;
            withEvent = PW_ShiftGenerationServices.patterns().publishPattern(draft).patternId;
            PW_ShiftPatternDraftDto plain = saturdays(role.Id, place.Id, 2);
            plain.startTime = '13:00';
            withoutEvent = PW_ShiftGenerationServices.patterns().publishPattern(plain).patternId;
        }
        Assert.areEqual(
            eventId,
            [SELECT PW_Event__c FROM PW_Shift_Pattern__c WHERE Id = :withEvent].PW_Event__c,
            'The pattern has Event Spring Food Drive'
        );
        List<PW_Shift__c> eventShifts = [SELECT PW_Event__c FROM PW_Shift__c WHERE PW_Shift_Pattern__c = :withEvent];
        Assert.areEqual(2, eventShifts.size(), 'Both Saturdays get a shift');
        for (PW_Shift__c shift : eventShifts) {
            Assert.areEqual(eventId, shift.PW_Event__c, 'Each shift has Event Spring Food Drive');
        }
        Assert.isNull(
            [SELECT PW_Event__c FROM PW_Shift_Pattern__c WHERE Id = :withoutEvent].PW_Event__c,
            'A schedule with no event leaves Event blank on the pattern'
        );
        Assert.areEqual(
            0,
            [SELECT COUNT() FROM PW_Shift__c WHERE PW_Shift_Pattern__c = :withoutEvent AND PW_Event__c != NULL],
            'A schedule with no event leaves Event blank on its shifts'
        );
    }

    @IsTest
    static void aUserWithNoPortwoodAccessPreviewsAndSavesNothing() {
        PW_Location__c place = warehouse();
        User coordinator = specCoordinator();
        Id roleId;
        System.runAs(coordinator) {
            roleId = sorter(place.Id).Id;
        }
        User nobody = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        Integer seen = 0;
        System.runAs(nobody) {
            try {
                seen = PW_ShiftGenerationServices.patterns().previewPattern(saturdays(roleId, place.Id, 4)).size();
            } catch (Exception e) {
                seen = 0;
            }
            try {
                PW_ShiftGenerationServices.patterns().publishPattern(saturdays(roleId, place.Id, 4));
            } catch (Exception e) {
                seen += 0;
            }
        }
        Assert.areEqual(0, seen, 'A user with no Portwood permission set sees no role to preview');
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Shift_Pattern__c], 'And saves no pattern');
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Shift__c], 'And saves no shift');
    }
}
