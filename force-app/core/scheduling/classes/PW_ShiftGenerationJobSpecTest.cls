/**
 * SHF-008: tests of generateShifts and the nightly PW_ShiftGenerationJob written apart from the code by a
 * separate test writer, from the generateShifts contract in score/contracts/shift-generation.yaml, the
 * SHF-002 nightly scenario in score/acceptance/shf.feature, and the SHF-002 test plan. generateShifts has
 * system callers, so these tests call it as the running user, the way the job does.
 */
@IsTest(testFor='ApexClass:PW_ShiftGenerationJob, ApexClass:PW_ShiftGenerationPatternsService')
private class PW_ShiftGenerationJobSpecTest {
    private static final String CHICAGO = 'America/Chicago';

    private static Date firstAfterToday(String weekday) {
        Date day = Date.today().addDays(1);
        while (Datetime.newInstance(day, Time.newInstance(12, 0, 0, 0)).format('E') != weekday) {
            day = day.addDays(1);
        }
        return day;
    }

    private static PW_Role__c role(String name, Id locationId) {
        return PW_TestDataFactoryPrograms.role().put('Name', name).put('PW_Location__c', locationId).insertOne();
    }

    private static Map<SObjectField, Object> pattern(Id roleId, String rule, Date madeThrough) {
        return new Map<SObjectField, Object>{
            PW_Shift_Pattern__c.PW_Role__c => roleId,
            PW_Shift_Pattern__c.PW_Recurrence_Rule__c => rule,
            PW_Shift_Pattern__c.PW_Start_Time__c => Time.newInstance(9, 0, 0, 0),
            PW_Shift_Pattern__c.PW_Duration_Minutes__c => 180,
            PW_Shift_Pattern__c.PW_Capacity__c => 6,
            PW_Shift_Pattern__c.PW_Starts_On__c => Date.today(),
            PW_Shift_Pattern__c.PW_Generate_Weeks_Ahead__c => 4,
            PW_Shift_Pattern__c.PW_Generated_Through__c => madeThrough,
            PW_Shift_Pattern__c.PW_Active__c => true
        };
    }

    private static Map<SObjectField, Object> inactive(Map<SObjectField, Object> values) {
        values.put(PW_Shift_Pattern__c.PW_Active__c, false);
        return values;
    }

    // generateShifts and the job have system callers; an admin stands in for the nightly run.
    private static User admin() {
        return PW_TestDataFactory.user().withPermissionSetGroup('PW_Admin').insertOne();
    }

    // Sorter every Saturday, made through the Saturday 3 weeks out, and Driver every Sunday, inactive.
    private static List<PW_Shift_Pattern__c> sorterAndDriver(Date saturday) {
        PW_Location__c place = warehouse();
        return PW_TestDataFactoryScheduling.shiftPattern()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    pattern(role('Sorter', place.Id).Id, 'FREQ=WEEKLY;BYDAY=SA', saturday.addDays(14)),
                    inactive(pattern(role('Driver', place.Id).Id, 'FREQ=WEEKLY;BYDAY=SU', firstAfterToday('Sun')))
                }
            );
    }

    // 200 active Saturday patterns of one role, each one Saturday short of 4 weeks ahead.
    private static List<PW_Shift_Pattern__c> twoHundredSaturdayPatterns() {
        Id roleId = role('Sorter', warehouse().Id).Id;
        Date saturday = firstAfterToday('Sat');
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Integer i = 0; i < 200; i++) {
            rows.add(pattern(roleId, 'FREQ=WEEKLY;BYDAY=SA', saturday.addDays(14)));
        }
        return PW_TestDataFactoryScheduling.shiftPattern().insertRows(rows);
    }

    private static String day(Datetime value) {
        return value.format('yyyy-MM-dd', CHICAGO);
    }

    private static String asText(Date value) {
        return Datetime.newInstance(value, Time.newInstance(12, 0, 0, 0)).format('yyyy-MM-dd');
    }

    private static PW_Location__c warehouse() {
        return PW_TestDataFactoryPrograms.location().put('PW_Time_Zone__c', CHICAGO).insertOne();
    }

    @IsTest
    static void nightlyExtendsTheActivePatternByOneSaturdayAndLeavesTheInactiveOne() {
        System.runAs(admin()) {
            Date saturday = firstAfterToday('Sat');
            List<PW_Shift_Pattern__c> patterns = sorterAndDriver(saturday);
            Id sorterPattern = patterns[0].Id;
            Id driverPattern = patterns[1].Id;
            List<Id> both = new List<Id>{ sorterPattern, driverPattern };
            Test.startTest();
            List<PW_GenerationResultDto> results = PW_ShiftGenerationServices.patterns().generateShifts(both);
            List<PW_GenerationResultDto> again = PW_ShiftGenerationServices.patterns().generateShifts(both);
            Test.stopTest();
            List<PW_Shift__c> made = [SELECT PW_Start__c FROM PW_Shift__c WHERE PW_Shift_Pattern__c = :sorterPattern];
            Assert.areEqual(1, made.size(), 'Sorter gains one shift, and the second run the same night makes no more');
            Assert.areEqual(asText(saturday.addDays(21)), day(made[0].PW_Start__c), 'On the Saturday 4 weeks out');
            Assert.areEqual(
                saturday.addDays(21),
                [SELECT PW_Generated_Through__c FROM PW_Shift_Pattern__c WHERE Id = :sorterPattern]
                .PW_Generated_Through__c,
                'Shifts Made Through moves to that Saturday'
            );
            Assert.areEqual(
                0,
                [SELECT COUNT() FROM PW_Shift__c WHERE PW_Shift_Pattern__c = :driverPattern],
                'The inactive Driver pattern gains no shift'
            );
            Integer created = null;
            for (PW_GenerationResultDto result : results) {
                if (result.patternId == sorterPattern) {
                    created = result.created;
                }
            }
            Assert.areEqual(1, created, 'The answer has a GenerationResult for Sorter with created 1');
            for (PW_GenerationResultDto result : again) {
                Assert.areEqual(0, result.created, 'Running again the same night creates nothing');
            }
        }
    }

    @IsTest
    static void aPatternsEventIsCopiedToTheShiftsItMakesAtNight() {
        System.runAs(admin()) {
            PW_Location__c place = warehouse();
            PW_Role__c sorter = role('Sorter', place.Id);
            Id eventId = PW_TestDataFactoryEvents.event()
                .withProgram([SELECT PW_Program__c FROM PW_Role__c WHERE Id = :sorter.Id].PW_Program__c)
                .withStatus('Published')
                .withStart(Datetime.now())
                .withEnd(Datetime.now().addDays(40))
                .insertOne()
                .Id;
            Map<SObjectField, Object> values = pattern(sorter.Id, 'FREQ=WEEKLY;BYDAY=SA', Date.today());
            values.put(PW_Shift_Pattern__c.PW_Event__c, eventId);
            Id patternId = PW_TestDataFactoryScheduling.shiftPattern()
                    .insertRows(new List<Map<SObjectField, Object>>{ values })[0]
                .Id;
            Test.startTest();
            PW_ShiftGenerationServices.patterns().generateShifts(new List<Id>{ patternId });
            Test.stopTest();
            List<PW_Shift__c> made = [SELECT PW_Event__c FROM PW_Shift__c WHERE PW_Shift_Pattern__c = :patternId];
            Assert.isFalse(made.isEmpty(), 'The nightly run makes the pattern\'s shifts');
            for (PW_Shift__c shift : made) {
                Assert.areEqual(eventId, shift.PW_Event__c, 'Each shift made at night has the pattern\'s Event');
            }
        }
    }

    @IsTest
    static void generateShiftsFor200PatternsStaysWithinBudget() {
        System.runAs(admin()) {
            List<PW_Shift_Pattern__c> made200 = twoHundredSaturdayPatterns();
            List<Id> ids = new List<Id>(new Map<Id, PW_Shift_Pattern__c>(made200).keySet());
            Test.startTest();
            List<PW_GenerationResultDto> results = PW_ShiftGenerationServices.patterns().generateShifts(ids);
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            Test.stopTest();
            Assert.areEqual(200, results.size(), 'One GenerationResult per pattern');
            Assert.areEqual(200, [SELECT COUNT() FROM PW_Shift__c], 'Each of the 200 patterns gains its shift');
            Assert.isTrue(queries <= 4, 'Within 4 SOQL queries, took ' + queries);
            Assert.isTrue(statements <= 2, 'Within 2 DML statements, took ' + statements);
            Assert.isTrue(cpu <= 8000, 'Within 8000 ms of CPU, took ' + cpu);
        }
    }

    @IsTest
    static void generateShiftsRefusesMoreThan200() {
        System.runAs(admin()) {
            List<Id> ids = new List<Id>();
            Id roleId = PW_TestDataFactoryPrograms.role().insertOne().Id;
            for (Integer i = 0; i < 201; i++) {
                ids.add(roleId);
            }
            String refusal;
            try {
                PW_ShiftGenerationServices.patterns().generateShifts(ids);
            } catch (PW_Exception e) {
                refusal = e.getLabelKey();
            }
            Assert.areEqual('PW_Error_Too_Many', refusal, '201 pattern Ids are refused with PW_Error_Too_Many');
        }
    }

    @IsTest
    static void theNightlyJobExtendsActivePatternsAndRunsAt0030() {
        System.runAs(admin()) {
            Date saturday = firstAfterToday('Sat');
            List<PW_Shift_Pattern__c> patterns = sorterAndDriver(saturday);
            Test.startTest();
            Database.executeBatch(new PW_ShiftGenerationJob(), PW_ShiftGenerationJob.BATCH_SIZE);
            Test.stopTest();
            Assert.areEqual(
                1,
                [SELECT COUNT() FROM PW_Shift__c WHERE PW_Shift_Pattern__c = :patterns[0].Id],
                'The job gives the active pattern its next shift'
            );
            Assert.areEqual(
                0,
                [SELECT COUNT() FROM PW_Shift__c WHERE PW_Shift_Pattern__c = :patterns[1].Id],
                'The job leaves the inactive pattern alone'
            );
            Assert.areEqual(
                '0 30 0 * * ?',
                new PW_ShiftGenerationJob().cronExpression(),
                'The job runs nightly at 00:30'
            );
        }
    }

    @IsTest
    static void theJobOver200PatternsInOneBatchStaysWithinTheGenerateShiftsBudget() {
        System.runAs(admin()) {
            List<PW_Shift_Pattern__c> made200 = twoHundredSaturdayPatterns();
            List<PW_Shift_Pattern__c> scope = made200;
            Test.startTest();
            new PW_ShiftGenerationJob().execute(null, scope);
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            Test.stopTest();
            Assert.areEqual(200, [SELECT COUNT() FROM PW_Shift__c], 'Each of the 200 patterns gains its shift');
            Assert.isTrue(queries <= 4, 'Within 4 SOQL queries, took ' + queries);
            Assert.isTrue(statements <= 2, 'Within 2 DML statements, took ' + statements);
            Assert.isTrue(cpu <= 8000, 'Within 8000 ms of CPU, took ' + cpu);
        }
    }
}
