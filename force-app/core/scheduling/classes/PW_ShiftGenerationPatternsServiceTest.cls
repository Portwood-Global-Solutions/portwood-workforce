/**
 * Tests for the Patterns part of the ShiftGeneration service: SHF-002 in score/tasks/shf.yaml and
 * its scenarios in score/acceptance/shf.feature. Records are made as the coordinator, who owns them.
 * Locations default to America/Chicago.
 */
@IsTest(testFor='ApexClass:PW_ShiftGenerationPatternsService, ApexClass:PW_ShiftGenerationPatternsSelector')
private class PW_ShiftGenerationPatternsServiceTest {
    private static final String CHICAGO = 'America/Chicago';

    private static PW_IShiftGenerationPatternsService service() {
        return PW_ShiftGenerationServices.patterns();
    }

    private static User coordinator() {
        return PW_TestDataFactory.user().withPermissionSetGroup('PW_Coordinator').insertOne();
    }

    // The next Saturday after today in Chicago; a week from today when today is Saturday.
    private static Date nextSaturday() {
        Date today = Date.valueOf(Datetime.now().format('yyyy-MM-dd', CHICAGO));
        Integer weekday = Math.mod(Date.newInstance(1900, 1, 7).daysBetween(today), 7);
        return today.addDays(weekday == 6 ? 7 : 6 - weekday);
    }

    private static PW_ShiftPatternDraftDto saturdays(Id roleId, Integer weeks) {
        PW_ShiftPatternDraftDto draft = new PW_ShiftPatternDraftDto();
        draft.roleId = roleId;
        draft.rule = 'FREQ=WEEKLY;BYDAY=SA';
        draft.startTime = '09:00';
        draft.durationMinutes = 180;
        draft.capacity = 6;
        draft.startsOn = nextSaturday();
        draft.weeksAhead = weeks;
        draft.skipDates = new List<Date>();
        draft.visibility = 'Public';
        return draft;
    }

    private static PW_Role__c roleAt(PW_Location__c location) {
        return PW_TestDataFactoryPrograms.role().put('Name', 'Sorter').put('PW_Location__c', location?.Id).insertOne();
    }

    private static Integer saved() {
        return [SELECT COUNT() FROM PW_Shift_Pattern__c WHERE Id != NULL WITH SYSTEM_MODE] +
            [SELECT COUNT() FROM PW_Shift__c WHERE Id != NULL WITH SYSTEM_MODE];
    }

    @IsTest
    static void previewShowsTheShiftsWithAClosedDateSkipped() {
        System.runAs(coordinator()) {
            PW_Location__c warehouse = PW_TestDataFactoryPrograms.location().put('Name', 'Main Warehouse').insertOne();
            PW_Role__c sorter = roleAt(warehouse);
            PW_TestDataFactoryPrograms.closedDate()
                .put('PW_Date__c', nextSaturday().addDays(14))
                .put('PW_Location__c', warehouse.Id)
                .put('PW_Reason__c', 'Holiday')
                .insertOne();
            PW_ShiftPatternDraftDto draft = saturdays(sorter.Id, 4);
            draft.locationId = warehouse.Id;

            Test.startTest();
            List<PW_ShiftPreviewDto> previews = service().previewPattern(draft);
            Integer queries = Limits.getQueries();
            Test.stopTest();

            Assert.areEqual(4, previews.size(), 'One preview for each of the next 4 Saturdays');
            for (Integer i = 0; i < 4; i++) {
                PW_ShiftPreviewDto preview = previews[i];
                Assert.areEqual(
                    nextSaturday().addDays(7 * i),
                    Date.valueOf(preview.startsAt.format('yyyy-MM-dd', CHICAGO)),
                    'Saturdays'
                );
                Assert.areEqual('09:00', preview.startsAt.format('HH:mm', CHICAGO), 'Starts at 9:00 Chicago time');
                Assert.areEqual('12:00', preview.endsAt.format('HH:mm', CHICAGO), 'Ends at 12:00 Chicago time');
                Assert.areEqual(6, preview.capacity, 'Six people');
                Assert.areEqual(i == 2, preview.skipped, 'Only the third Saturday is skipped');
            }
            Assert.areEqual('Holiday', previews[2].skipReason, 'The skip names the closed date');
            Assert.areEqual(0, saved(), 'No Shift or Shift Pattern is saved');
            Assert.isTrue(queries <= 4, 'Within 4 SOQL: ' + queries);
        }
    }

    @IsTest
    static void previewSkipsPickedDatesAndFollowsDaysAndIntervals() {
        System.runAs(coordinator()) {
            PW_Role__c sorter = roleAt(null);
            PW_ShiftPatternDraftDto picked = saturdays(sorter.Id, 4);
            picked.skipDates = new List<Date>{ nextSaturday().addDays(7) };
            PW_ShiftPatternDraftDto everyOther = saturdays(sorter.Id, 4);
            everyOther.rule = 'FREQ=WEEKLY;BYDAY=SA;INTERVAL=2';
            PW_ShiftPatternDraftDto weekdays = saturdays(sorter.Id, 2);
            weekdays.rule = 'FREQ=DAILY;BYDAY=MO,WE';
            PW_ShiftPatternDraftDto startDay = saturdays(sorter.Id, 3);
            startDay.rule = 'freq=weekly';

            List<PW_ShiftPreviewDto> pickedPreviews = service().previewPattern(picked);
            Assert.areEqual(4, pickedPreviews.size(), 'Four Saturdays');
            Assert.isTrue(pickedPreviews[1].skipped, 'The second Saturday is skipped');
            Assert.isNull(pickedPreviews[1].skipReason, 'A picked date needs no reason');
            Assert.isFalse(
                pickedPreviews[0].skipped || pickedPreviews[2].skipped || pickedPreviews[3].skipped,
                'The rest are made'
            );
            Assert.areEqual(2, service().previewPattern(everyOther).size(), 'Every other Saturday');
            Assert.areEqual(4, service().previewPattern(weekdays).size(), 'Two Mondays and two Wednesdays');
            Assert.areEqual(
                3,
                service().previewPattern(startDay).size(),
                'A weekly rule with no day repeats on the start day'
            );
        }
    }

    @IsTest
    static void previewRefusesARuleItCannotRead() {
        System.runAs(coordinator()) {
            PW_Role__c sorter = roleAt(null);
            List<String> rules = new List<String>{
                'EVERY SOMETIMES',
                'FREQ=WEEKLY;BYDAY=XX',
                'FREQ=MONTHLY',
                'FREQ=WEEKLY;INTERVAL=0',
                'FREQ=WEEKLY;INTERVAL=abc',
                'FREQ=WEEKLY;FREQ=DAILY',
                'BYDAY=SA'
            };
            for (String rule : rules) {
                PW_ShiftPatternDraftDto draft = saturdays(sorter.Id, 4);
                draft.rule = rule;
                assertRefused(draft, PW_ShiftGenerationPatternsService.LABEL_BAD_RULE, false);
            }
            Assert.areEqual(0, saved(), 'Nothing is saved');
        }
    }

    @IsTest
    static void previewRefusesTooManyShiftsAndAllowsExactlyTheLimit() {
        System.runAs(coordinator()) {
            PW_Role__c sorter = roleAt(null);
            PW_ShiftPatternDraftDto twoYears = saturdays(sorter.Id, 104);
            twoYears.rule = 'FREQ=DAILY';
            assertRefused(twoYears, PW_ShiftGenerationPatternsService.LABEL_TOO_MANY_SHIFTS, false);

            Integer shiftLimit = PW_Settings__mdt.getInstance('Default')?.PW_Shift_Limit__c?.intValue() ?? 500;
            PW_ShiftPatternDraftDto atLimit = saturdays(sorter.Id, 999);
            atLimit.rule = 'FREQ=DAILY';
            atLimit.startsOn = nextSaturday();
            atLimit.endsOn = atLimit.startsOn.addDays(shiftLimit - 1);
            Assert.areEqual(shiftLimit, service().previewPattern(atLimit).size(), 'Exactly the limit is allowed');
            atLimit.endsOn = atLimit.endsOn.addDays(1);
            assertRefused(atLimit, PW_ShiftGenerationPatternsService.LABEL_TOO_MANY_SHIFTS, false);
        }
    }

    @IsTest
    static void previewRefusesAnswersThatAreNotValid() {
        System.runAs(coordinator()) {
            PW_Role__c sorter = roleAt(null);
            PW_Role__c gone = roleAt(null);
            delete gone;
            List<PW_ShiftPatternDraftDto> drafts = new List<PW_ShiftPatternDraftDto>();
            for (Integer i = 0; i < 11; i++) {
                drafts.add(saturdays(sorter.Id, 4));
            }
            drafts[0].durationMinutes = 0;
            drafts[1].capacity = 0;
            drafts[2].startTime = '25:00';
            drafts[3].endsOn = drafts[3].startsOn.addDays(-1);
            drafts[4].visibility = 'Everyone';
            drafts[5].roleId = null;
            drafts[6].locationId = sorter.Id;
            drafts[7].eventId = sorter.Id;
            drafts[8].rule = ' ';
            drafts[9].skipDates = new List<Date>{ null };
            drafts[10].roleId = gone.Id;
            for (PW_ShiftPatternDraftDto draft : drafts) {
                assertRefused(draft, PW_Exception.LABEL_VALIDATION, false);
            }
            assertRefused(null, PW_Exception.LABEL_VALIDATION, false);
            Assert.areEqual(0, saved(), 'Nothing is saved');
        }
    }

    @IsTest
    static void previewAndPublishRefuseAUserWithoutAPortwoodPermissionSet() {
        PW_Role__c sorter = roleAt(null);
        User outsider = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(outsider) {
            assertRefused(saturdays(sorter.Id, 4), PW_Exception.LABEL_NOT_AUTHORIZED, false);
            assertRefused(saturdays(sorter.Id, 4), PW_Exception.LABEL_NOT_AUTHORIZED, true);
        }
        Assert.areEqual(0, saved(), 'No Shift or Shift Pattern is saved');
    }

    @IsTest
    static void publishSavesTheScheduleAndMakesItsShifts() {
        System.runAs(coordinator()) {
            PW_Location__c warehouse = PW_TestDataFactoryPrograms.location().put('Name', 'Main Warehouse').insertOne();
            PW_Role__c sorter = roleAt(warehouse);
            PW_TestDataFactoryPrograms.closedDate()
                .put('PW_Date__c', nextSaturday().addDays(14))
                .put('PW_Location__c', warehouse.Id)
                .insertOne();
            PW_ShiftPatternDraftDto draft = saturdays(sorter.Id, 4);

            Test.startTest();
            PW_GenerationResultDto result = service().publishPattern(draft);
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Test.stopTest();

            PW_Shift_Pattern__c pattern = [
                SELECT
                    PW_Role__c,
                    PW_Recurrence_Rule__c,
                    PW_Start_Time__c,
                    PW_Duration_Minutes__c,
                    PW_Capacity__c,
                    PW_Starts_On__c,
                    PW_Generate_Weeks_Ahead__c,
                    PW_Active__c,
                    PW_Generated_Through__c,
                    PW_Event__c,
                    PW_Visibility__c
                FROM PW_Shift_Pattern__c
                WHERE Id = :result.patternId
                WITH SYSTEM_MODE
            ];
            Assert.areEqual(sorter.Id, pattern.PW_Role__c, 'The pattern is for the role');
            Assert.areEqual('FREQ=WEEKLY;BYDAY=SA', pattern.PW_Recurrence_Rule__c, 'The rule is saved');
            Assert.areEqual(Time.newInstance(9, 0, 0, 0), pattern.PW_Start_Time__c, 'Start time 9:00');
            Assert.areEqual(180, pattern.PW_Duration_Minutes__c, 'Length 180');
            Assert.areEqual(6, pattern.PW_Capacity__c, 'People needed 6');
            Assert.areEqual(4, pattern.PW_Generate_Weeks_Ahead__c, 'Weeks ahead 4');
            Assert.isTrue(pattern.PW_Active__c, 'Active');
            Assert.areEqual(
                nextSaturday().addDays(21),
                pattern.PW_Generated_Through__c,
                'Made through the last Saturday'
            );
            Assert.isNull(pattern.PW_Event__c, 'No event');
            List<PW_Shift__c> shifts = [
                SELECT
                    PW_Shift_Pattern__c,
                    PW_Start__c,
                    PW_Capacity__c,
                    PW_Status__c,
                    PW_Location__c,
                    PW_Event__c,
                    PW_Visibility__c
                FROM PW_Shift__c
                WHERE PW_Role__c = :sorter.Id
                WITH SYSTEM_MODE
                ORDER BY PW_Start__c
            ];
            Assert.areEqual(3, shifts.size(), 'Three shifts, the closed date skipped');
            for (PW_Shift__c shift : shifts) {
                Assert.areEqual(result.patternId, shift.PW_Shift_Pattern__c, 'Linked to the pattern');
                Assert.areEqual('Open', shift.PW_Status__c, 'Open');
                Assert.areEqual(6, shift.PW_Capacity__c, 'People needed 6');
                Assert.areEqual(warehouse.Id, shift.PW_Location__c, 'At the role location');
                Assert.areEqual('Public', shift.PW_Visibility__c, 'Visibility is copied');
                Assert.areNotEqual(
                    nextSaturday().addDays(14),
                    Date.valueOf(shift.PW_Start__c.format('yyyy-MM-dd', CHICAGO)),
                    'None on the closed date'
                );
            }
            Assert.areEqual(3, result.created, 'Created 3');
            Assert.areEqual(1, result.skipped, 'Skipped 1');
            Assert.areEqual(shifts[0].Id, result.firstShiftId, 'The first shift is next Saturday');
            Assert.isTrue(queries <= 5, 'Within 5 SOQL: ' + queries);
            Assert.isTrue(statements <= 3, 'Within 3 DML: ' + statements);
        }
    }

    @IsTest
    static void aScheduleForAnEventPutsTheEventOnThePatternAndItsShifts() {
        System.runAs(coordinator()) {
            PW_Role__c sorter = roleAt(null);
            PW_Event__c drive = PW_TestDataFactoryEvents.event()
                .put('Name', 'Spring Food Drive')
                .put('PW_Program__c', sorter.PW_Program__c)
                .insertOne();
            PW_ShiftPatternDraftDto draft = saturdays(sorter.Id, 2);
            draft.eventId = drive.Id;

            PW_GenerationResultDto result = service().publishPattern(draft);

            PW_Shift_Pattern__c pattern = [
                SELECT PW_Event__c
                FROM PW_Shift_Pattern__c
                WHERE Id = :result.patternId
                WITH SYSTEM_MODE
            ];
            Assert.areEqual(drive.Id, pattern.PW_Event__c, 'The pattern has the event');
            List<PW_Shift__c> shifts = [
                SELECT PW_Event__c
                FROM PW_Shift__c
                WHERE PW_Shift_Pattern__c = :result.patternId
                WITH SYSTEM_MODE
            ];
            Assert.areEqual(2, shifts.size(), 'Two shifts');
            for (PW_Shift__c shift : shifts) {
                Assert.areEqual(drive.Id, shift.PW_Event__c, 'Each shift has the event');
            }
        }
    }

    @IsTest
    static void publishRefusesAnUnreadableRuleOrAMissingEventAndSavesNothing() {
        System.runAs(coordinator()) {
            PW_Role__c sorter = roleAt(null);
            PW_Event__c gone = PW_TestDataFactoryEvents.event().put('PW_Program__c', sorter.PW_Program__c).insertOne();
            delete gone;
            PW_ShiftPatternDraftDto badRule = saturdays(sorter.Id, 4);
            badRule.rule = 'FREQ=WEEKLY;BYDAY=XX';
            PW_ShiftPatternDraftDto missingEvent = saturdays(sorter.Id, 4);
            missingEvent.eventId = gone.Id;

            assertRefused(badRule, PW_ShiftGenerationPatternsService.LABEL_BAD_RULE, true);
            assertRefused(missingEvent, PW_Exception.LABEL_VALIDATION, true);
            Assert.areEqual(0, saved(), 'No Shift or Shift Pattern is saved');
        }
    }

    @IsTest
    static void publishingAgainChangesThePatternAndMakesOnlyNewShifts() {
        System.runAs(coordinator()) {
            PW_Role__c sorter = roleAt(null);
            PW_Role__c other = roleAt(null);
            PW_ShiftPatternDraftDto draft = saturdays(sorter.Id, 2);
            draft.patternId = service().publishPattern(draft).patternId;
            draft.weeksAhead = 3;
            draft.capacity = 8;

            PW_GenerationResultDto again = service().publishPattern(draft);

            Assert.areEqual(draft.patternId, again.patternId, 'The same pattern');
            Assert.areEqual(1, again.created, 'Only the new Saturday is made');
            Assert.areEqual(
                3,
                [SELECT COUNT() FROM PW_Shift__c WHERE PW_Shift_Pattern__c = :draft.patternId WITH SYSTEM_MODE],
                'Three shifts'
            );
            PW_Shift_Pattern__c pattern = [
                SELECT PW_Capacity__c
                FROM PW_Shift_Pattern__c
                WHERE Id = :draft.patternId
                WITH SYSTEM_MODE
            ];
            Assert.areEqual(8, pattern.PW_Capacity__c, 'The pattern is changed');
            draft.roleId = other.Id;
            assertRefused(draft, PW_Exception.LABEL_VALIDATION, true);
        }
    }

    @IsTest
    static void publishTranslatesADatabaseRefusalAndSavesNothing() {
        System.runAs(coordinator()) {
            PW_Role__c sorter = roleAt(null);
            PW_ShiftPatternDraftDto draft = saturdays(sorter.Id, 2);
            // 400 dates are more than Dates To Skip holds, so the database refuses the pattern.
            for (Integer i = 0; i < 400; i++) {
                draft.skipDates.add(Date.today().addDays(1000 + i));
            }

            assertRefused(draft, PW_Exception.LABEL_VALIDATION, true);
            Assert.areEqual(0, saved(), 'Nothing is saved');
        }
    }

    @IsTest
    static void generateMakesTheNextWeeksForTwoHundredPatternsWithinBudget() {
        System.runAs(coordinator()) {
            PW_Role__c sorter = roleAt(null);
            List<PW_Shift_Pattern__c> patterns = PW_TestDataFactoryScheduling.shiftPattern()
                .put('PW_Role__c', sorter.Id)
                .put('PW_Starts_On__c', nextSaturday())
                .put('PW_Generate_Weeks_Ahead__c', 2)
                .insertMany(200);
            List<Id> patternIds = new List<Id>(new Map<Id, PW_Shift_Pattern__c>(patterns).keySet());

            Test.startTest();
            List<PW_GenerationResultDto> results = service().generateShifts(patternIds);
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Test.stopTest();

            Assert.areEqual(200, results.size(), 'One result per pattern');
            for (PW_GenerationResultDto result : results) {
                Assert.areEqual(2, result.created, 'Two Saturdays each');
                Assert.isNotNull(result.firstShiftId, 'The first shift');
            }
            Assert.areEqual(
                400,
                [SELECT COUNT() FROM PW_Shift__c WHERE PW_Role__c = :sorter.Id WITH SYSTEM_MODE],
                '400 shifts'
            );
            Assert.isTrue(queries <= 4, 'Within 4 SOQL: ' + queries);
            Assert.isTrue(statements <= 2, 'Within 2 DML: ' + statements);
            Assert.areEqual(
                200,
                [SELECT COUNT() FROM PW_Shift_Pattern__c WHERE PW_Generated_Through__c != NULL WITH SYSTEM_MODE],
                'Every pattern records how far it made shifts'
            );
            for (PW_GenerationResultDto again : service().generateShifts(patternIds)) {
                Assert.areEqual(0, again.created, 'A second run makes no copies');
            }
        }
    }

    @IsTest
    static void generateSkipsClosedAndPickedDatesInactivePatternsAndAPatternItCannotRead() {
        System.runAs(coordinator()) {
            PW_Role__c sorter = roleAt(null);
            Date first = nextSaturday();
            PW_TestDataFactoryPrograms.closedDate()
                .put('PW_Date__c', first.addDays(7))
                .put('PW_Program__c', sorter.PW_Program__c)
                .insertOne();
            List<PW_Shift_Pattern__c> patterns = PW_TestDataFactoryScheduling.shiftPattern()
                .put('PW_Role__c', sorter.Id)
                .put('PW_Starts_On__c', first)
                .put('PW_Generate_Weeks_Ahead__c', 3)
                .insertMany(4);
            update new List<PW_Shift_Pattern__c>{
                new PW_Shift_Pattern__c(Id = patterns[0].Id, PW_Skip_Dates__c = String.valueOf(first.addDays(14))),
                new PW_Shift_Pattern__c(Id = patterns[1].Id, PW_Active__c = false),
                new PW_Shift_Pattern__c(Id = patterns[2].Id, PW_Recurrence_Rule__c = 'FREQ=MONTHLY'),
                new PW_Shift_Pattern__c(Id = patterns[3].Id, PW_Ends_On__c = first)
            };

            List<PW_GenerationResultDto> results = service()
                .generateShifts(new List<Id>(new Map<Id, PW_Shift_Pattern__c>(patterns).keySet()));

            Map<Id, PW_GenerationResultDto> byPattern = new Map<Id, PW_GenerationResultDto>();
            for (PW_GenerationResultDto result : results) {
                byPattern.put(result.patternId, result);
            }
            Assert.areEqual(
                new Set<Id>{ patterns[0].Id, patterns[3].Id },
                byPattern.keySet(),
                'Only active, readable patterns'
            );
            Assert.areEqual(1, byPattern.get(patterns[0].Id).created, 'Only the first Saturday is made');
            Assert.areEqual(
                2,
                byPattern.get(patterns[0].Id).skipped,
                'The closed and the picked Saturdays are skipped'
            );
            Assert.areEqual(1, byPattern.get(patterns[3].Id).created, 'Nothing after the end date');
            PW_Shift_Pattern__c unreadable = [
                SELECT PW_Generated_Through__c
                FROM PW_Shift_Pattern__c
                WHERE Id = :patterns[2].Id
                WITH SYSTEM_MODE
            ];
            Assert.isNull(unreadable.PW_Generated_Through__c, 'A pattern it cannot read is left as it was');
            Assert.isTrue(service().generateShifts(null).isEmpty(), 'No patterns, no results');
        }
    }

    @IsTest
    static void generateStopsAtTheShiftLimitAndGoesOnTheNextNight() {
        System.runAs(coordinator()) {
            PW_Role__c sorter = roleAt(null);
            Integer shiftLimit = PW_Settings__mdt.getInstance('Default')?.PW_Shift_Limit__c?.intValue() ?? 500;
            PW_Shift_Pattern__c daily = PW_TestDataFactoryScheduling.shiftPattern()
                .put('PW_Role__c', sorter.Id)
                .put('PW_Recurrence_Rule__c', 'FREQ=DAILY')
                .put('PW_Starts_On__c', nextSaturday())
                .put('PW_Generate_Weeks_Ahead__c', 999)
                .insertOne();

            PW_GenerationResultDto result = service().generateShifts(new List<Id>{ daily.Id })[0];

            Assert.areEqual(shiftLimit, result.created, 'Stops at the shift limit');
            PW_Shift_Pattern__c saved = [
                SELECT PW_Generated_Through__c
                FROM PW_Shift_Pattern__c
                WHERE Id = :daily.Id
                WITH SYSTEM_MODE
            ];
            Assert.areEqual(
                nextSaturday().addDays(shiftLimit - 1),
                saved.PW_Generated_Through__c,
                'Made through the last shift'
            );
        }
    }

    @IsTest
    static void generateRefusesMoreThanTwoHundredPatterns() {
        System.runAs(coordinator()) {
            PW_Shift_Pattern__c pattern = PW_TestDataFactoryScheduling.shiftPattern().insertOne();
            List<Id> patternIds = new List<Id>();
            for (Integer i = 0; i <= PW_ShiftGenerationPatternsService.MAX_PATTERNS; i++) {
                patternIds.add(pattern.Id);
            }
            try {
                service().generateShifts(patternIds);
                Assert.fail('More than 200 patterns are refused');
            } catch (PW_Exception error) {
                Assert.areEqual(PW_ShiftGenerationPatternsService.LABEL_TOO_MANY, error.getLabelKey(), 'Too many');
            }
            Assert.areEqual(0, [SELECT COUNT() FROM PW_Shift__c WHERE Id != NULL WITH SYSTEM_MODE], 'No shifts');
        }
    }

    private static void assertRefused(PW_ShiftPatternDraftDto draft, String labelKey, Boolean publish) {
        try {
            if (publish) {
                service().publishPattern(draft);
            } else {
                service().previewPattern(draft);
            }
            Assert.fail('The schedule is refused');
        } catch (PW_Exception error) {
            Assert.areEqual(labelKey, error.getLabelKey(), 'Refused with ' + labelKey);
        }
    }
}
