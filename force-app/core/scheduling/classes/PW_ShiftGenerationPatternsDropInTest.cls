/**
 * Tests for drop-in (Open-Ended) schedules in the Patterns part of the ShiftGeneration service
 * (SHF-002, A23): the pattern and every shift it makes are Open-Ended with People Needed 0. Split
 * from PW_ShiftGenerationPatternsServiceTest to keep each test class small.
 */
@IsTest(testFor='ApexClass:PW_ShiftGenerationPatternsService, ApexClass:PW_ShiftGenerationPatternsSelector')
private class PW_ShiftGenerationPatternsDropInTest {
    private static PW_IShiftGenerationPatternsService service() {
        return PW_ShiftGenerationServices.patterns();
    }

    private static User coordinator() {
        return PW_TestDataFactory.user().withPermissionSetGroup('PW_Coordinator').insertOne();
    }

    private static PW_Role__c sorter() {
        return PW_TestDataFactoryPrograms.role().put('Name', 'Drop-in Sorter').insertOne();
    }

    // A week from today: any 14 days ahead hold two Saturdays, any 7 days one.
    private static Date nextWeek() {
        return Date.today().addDays(7);
    }

    private static PW_ShiftPatternDraftDto dropInSaturdays(Id roleId) {
        PW_ShiftPatternDraftDto draft = new PW_ShiftPatternDraftDto();
        draft.roleId = roleId;
        draft.rule = 'FREQ=WEEKLY;BYDAY=SA';
        draft.startTime = '10:00';
        draft.durationMinutes = 120;
        draft.capacity = 0;
        draft.openEnded = true;
        draft.startsOn = nextWeek();
        draft.weeksAhead = 2;
        draft.skipDates = new List<Date>();
        draft.visibility = 'Public';
        return draft;
    }

    @IsTest
    static void aDropInScheduleSavesOpenEndedOnThePatternAndItsShifts() {
        System.runAs(coordinator()) {
            PW_Role__c sorter = sorter();
            PW_ShiftPatternDraftDto draft = dropInSaturdays(sorter.Id);

            List<PW_ShiftPreviewDto> previews = service().previewPattern(draft);
            PW_GenerationResultDto result = service().publishPattern(draft);

            Assert.areEqual(0, previews[0].capacity, 'A drop-in preview has no People Needed');
            PW_Shift_Pattern__c pattern = [
                SELECT PW_Open_Ended__c, PW_Capacity__c
                FROM PW_Shift_Pattern__c
                WHERE Id = :result.patternId
                WITH SYSTEM_MODE
            ];
            Assert.isTrue(pattern.PW_Open_Ended__c, 'The pattern is Open-Ended');
            Assert.areEqual(0, pattern.PW_Capacity__c, 'with People Needed 0');
            List<PW_Shift__c> shifts = [
                SELECT PW_Open_Ended__c, PW_Capacity__c
                FROM PW_Shift__c
                WHERE PW_Shift_Pattern__c = :result.patternId
                WITH SYSTEM_MODE
            ];
            Assert.areEqual(2, shifts.size(), 'Two shifts');
            for (PW_Shift__c shift : shifts) {
                Assert.isTrue(shift.PW_Open_Ended__c, 'Each shift is Open-Ended');
                Assert.areEqual(0, shift.PW_Capacity__c, 'with People Needed 0');
            }
        }
    }

    @IsTest
    static void theNightlyRunCopiesOpenEndedToNewShifts() {
        System.runAs(coordinator()) {
            PW_Role__c sorter = sorter();
            PW_Shift_Pattern__c dropIn = PW_TestDataFactoryScheduling.shiftPattern()
                .put('PW_Role__c', sorter.Id)
                .put('PW_Starts_On__c', nextWeek())
                .put('PW_Generate_Weeks_Ahead__c', 1)
                .put('PW_Open_Ended__c', true)
                .put('PW_Capacity__c', 0)
                .insertOne();

            List<PW_GenerationResultDto> results = service().generateShifts(new List<Id>{ dropIn.Id });

            Assert.areEqual(1, results[0].created, 'One Saturday');
            PW_Shift__c shift = [
                SELECT PW_Open_Ended__c, PW_Capacity__c
                FROM PW_Shift__c
                WHERE Id = :results[0].firstShiftId
                WITH SYSTEM_MODE
            ];
            Assert.isTrue(shift.PW_Open_Ended__c, 'The shift copies Open-Ended');
            Assert.areEqual(0, shift.PW_Capacity__c, 'and People Needed 0');
        }
    }
}
