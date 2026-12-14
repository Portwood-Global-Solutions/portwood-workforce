/**
 * Tests for PW_InsightsSnapshotsService: the night's Metric Snapshots per program, chapter, and
 * organization, taking a day twice, rebuilding past days, and who may rebuild.
 */
@IsTest(testFor='ApexClass:PW_InsightsSnapshotsService')
private class PW_InsightsSnapshotsServiceTest {
    private static final Date YESTERDAY = Date.today().addDays(-1);

    private static User admin() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Admin' });
    }

    private static PW_Shift__c shiftIn(Id programId, Date day) {
        Id roleId = PW_TestDataFactoryPrograms.role().withProgram(programId).insertOne().Id;
        Datetime noon = Datetime.newInstance(day, Time.newInstance(12, 0, 0, 0));
        return PW_TestDataFactoryScheduling.shift()
            .withRole(roleId)
            .withStart(noon)
            .withEnd(noon.addHours(3))
            .insertOne();
    }

    private static List<PW_Assignment__c> completed(Id shiftId, Integer count) {
        List<Map<Schema.SObjectField, Object>> rows = new List<Map<Schema.SObjectField, Object>>();
        for (Contact person : PW_TestDataFactory.createContacts(count)) {
            rows.add(
                new Map<Schema.SObjectField, Object>{
                    PW_Assignment__c.PW_Shift__c => shiftId,
                    PW_Assignment__c.PW_Contact__c => person.Id,
                    PW_Assignment__c.PW_Status__c => 'Completed',
                    PW_Assignment__c.PW_Hours__c => 2
                }
            );
        }
        return PW_TestDataFactoryScheduling.assignment().insertRows(rows);
    }

    private static List<PW_Metric_Snapshot__c> saved(String period, Date start, String metric) {
        return [
            SELECT PW_Program__c, PW_Chapter__c, PW_Value__c, PW_Unique_Ref__c
            FROM PW_Metric_Snapshot__c
            WHERE PW_Period_Type__c = :period AND PW_Period_Start__c = :start AND PW_Metric__c = :metric
            WITH SYSTEM_MODE
        ];
    }

    @IsTest
    static void writesDayWeekAndMonthRowsPerProgramChapterAndOrganization() {
        User andy = admin();
        Id north = PW_TestDataFactoryPrograms.chapter().insertOne().Id;
        Id foodBank = PW_TestDataFactoryPrograms.program().put('PW_Chapter__c', north).insertOne().Id;
        completed(shiftIn(foodBank, YESTERDAY).Id, 3);
        PW_SnapshotResultDto result;
        System.runAs(andy) {
            result = new PW_InsightsSnapshotsService().takeSnapshots(YESTERDAY);
        }
        Assert.areEqual(YESTERDAY, result.snapshotDate, 'The day asked for');
        Assert.isTrue(result.rowsWritten > 0, 'Rows written');
        // Retention Rate stays empty: nobody here first served over a year ago.
        Assert.areEqual(7, result.metrics, 'Every metric that has a value');
        Map<String, Decimal> hoursByGroup = new Map<String, Decimal>();
        for (PW_Metric_Snapshot__c row : saved('Day', YESTERDAY, 'Hours')) {
            hoursByGroup.put(row.PW_Program__c + '|' + row.PW_Chapter__c, row.PW_Value__c);
            Assert.isTrue(row.PW_Unique_Ref__c.contains(String.valueOf(YESTERDAY)), 'The key has the date');
            Assert.isTrue(row.PW_Unique_Ref__c.contains('Hours'), 'The key has the metric');
        }
        Assert.isTrue(hoursByGroup.get(foodBank + '|' + north) == 6, 'Three people times two hours for the program');
        Assert.isTrue(hoursByGroup.get('null|' + north) == 6, 'The chapter row');
        Assert.isTrue(hoursByGroup.get('null|null') == 6, 'The whole-organization row');
        Assert.isTrue(
            saved('Month', YESTERDAY.toStartOfMonth(), 'Active People')[0].PW_Value__c == 3,
            'Three people this month'
        );
        Assert.isFalse(
            saved('Week', PW_InsightsSnapshotsServiceTest.monday(YESTERDAY), 'Fill Rate').isEmpty(),
            'A week row'
        );
        for (PW_Metric_Snapshot__c row : saved('Day', YESTERDAY, 'Fill Rate')) {
            Assert.isTrue(row.PW_Value__c == 60, 'Three of five places: ' + row.PW_Value__c);
        }
    }

    private static Date monday(Date day) {
        return day.addDays(-Math.mod(Date.newInstance(1900, 1, 1).daysBetween(day), 7));
    }

    @IsTest
    static void takingADayTwiceDoesNotDoubleCount() {
        User andy = admin();
        Id foodBank = PW_TestDataFactoryPrograms.program().insertOne().Id;
        completed(shiftIn(foodBank, YESTERDAY).Id, 2);
        System.runAs(andy) {
            PW_InsightsSnapshotsService service = new PW_InsightsSnapshotsService();
            service.takeSnapshots(YESTERDAY);
            service.takeSnapshots(YESTERDAY);
        }
        Map<String, Integer> perKey = new Map<String, Integer>();
        for (PW_Metric_Snapshot__c row : [SELECT PW_Unique_Ref__c FROM PW_Metric_Snapshot__c WITH SYSTEM_MODE]) {
            Assert.isFalse(perKey.containsKey(row.PW_Unique_Ref__c), 'One row per key: ' + row.PW_Unique_Ref__c);
            perKey.put(row.PW_Unique_Ref__c, 1);
        }
        Assert.isTrue(saved('Day', YESTERDAY, 'Hours')[0].PW_Value__c == 4, 'Still two people times two hours');
    }

    @IsTest
    static void rebuildsPastDaysAfterAnImport() {
        User andy = admin();
        Id foodBank = PW_TestDataFactoryPrograms.program().insertOne().Id;
        Date lastMonday = monday(Date.today()).addDays(-7);
        List<Map<Schema.SObjectField, Object>> zeros = new List<Map<Schema.SObjectField, Object>>();
        for (Integer offset = 0; offset < 7; offset++) {
            zeros.add(
                new Map<Schema.SObjectField, Object>{
                    PW_Metric_Snapshot__c.PW_Program__c => foodBank,
                    PW_Metric_Snapshot__c.PW_Metric__c => 'Hours',
                    PW_Metric_Snapshot__c.PW_Period_Type__c => 'Day',
                    PW_Metric_Snapshot__c.PW_Period_Start__c => lastMonday.addDays(offset),
                    PW_Metric_Snapshot__c.PW_Value__c => 0
                }
            );
        }
        PW_TestDataFactoryOperations.metricSnapshot().insertRows(zeros);
        List<Map<Schema.SObjectField, Object>> entries = new List<Map<Schema.SObjectField, Object>>();
        for (Contact person : PW_TestDataFactory.createContacts(5)) {
            entries.add(
                new Map<Schema.SObjectField, Object>{
                    PW_Time_Entry__c.PW_Contact__c => person.Id,
                    PW_Time_Entry__c.PW_Program__c => foodBank,
                    PW_Time_Entry__c.PW_Status__c => 'Approved',
                    PW_Time_Entry__c.PW_Hours__c => 4,
                    PW_Time_Entry__c.PW_Date__c => lastMonday.addDays(1)
                }
            );
        }
        PW_TestDataFactoryScheduling.timeEntry().insertRows(entries);
        PW_DateRangeDto lastWeek = new PW_DateRangeDto();
        lastWeek.startDate = lastMonday;
        lastWeek.endDate = lastMonday.addDays(6);
        Integer queued;
        System.runAs(andy) {
            Test.startTest();
            queued = new PW_InsightsSnapshotsService().rebuildSnapshots(lastWeek);
            Test.stopTest();
        }
        Assert.areEqual(7, queued, 'Seven days queued');
        List<PW_Metric_Snapshot__c> tuesday = [
            SELECT PW_Value__c
            FROM PW_Metric_Snapshot__c
            WHERE
                PW_Period_Type__c = 'Day'
                AND PW_Period_Start__c = :lastMonday.addDays(1)
                AND PW_Metric__c = 'Hours'
                AND PW_Program__c = :foodBank
            WITH SYSTEM_MODE
        ];
        Assert.areEqual(1, tuesday.size(), 'The old row is updated, not copied');
        Assert.isTrue(tuesday[0].PW_Value__c == 20, 'Five entries times four hours: ' + tuesday[0].PW_Value__c);
    }

    @IsTest
    static void onlyAnAdminRebuildsAndRangesAreChecked() {
        User casey = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
        User una = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        User andy = admin();
        PW_DateRangeDto lastWeek = new PW_DateRangeDto();
        lastWeek.startDate = Date.today().addDays(-7);
        lastWeek.endDate = Date.today().addDays(-1);
        PW_DateRangeDto sixYears = new PW_DateRangeDto();
        sixYears.startDate = Date.today().addYears(-6);
        sixYears.endDate = Date.today();
        System.runAs(casey) {
            Assert.areEqual(
                PW_Exception.LABEL_NOT_AUTHORIZED,
                refusal(lastWeek),
                'A coordinator may only read snapshots'
            );
        }
        System.runAs(una) {
            Assert.areEqual(PW_Exception.LABEL_NOT_AUTHORIZED, refusal(lastWeek), 'No Portwood access');
        }
        System.runAs(andy) {
            Assert.areEqual('PW_Error_Ins_Range_Too_Long', refusal(sixYears), 'Six years is too long');
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, refusal(null), 'No range');
        }
        Assert.areEqual(0, [SELECT COUNT() FROM AsyncApexJob WITH SYSTEM_MODE], 'No snapshot job queued');
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Metric_Snapshot__c WITH SYSTEM_MODE], 'No snapshot changed');
    }

    private static String refusal(PW_DateRangeDto range) {
        try {
            new PW_InsightsSnapshotsService().rebuildSnapshots(range);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    @IsTest
    static void twoHundredAssignmentsAcrossTenProgramsStayWithinBudget() {
        User andy = admin();
        List<PW_Program__c> programs = PW_TestDataFactoryPrograms.program().insertMany(10);
        List<Id> shiftIds = new List<Id>();
        for (PW_Program__c program : programs) {
            shiftIds.add(shiftIn(program.Id, YESTERDAY).Id);
        }
        List<Map<Schema.SObjectField, Object>> rows = new List<Map<Schema.SObjectField, Object>>();
        List<Contact> people = PW_TestDataFactory.createContacts(200);
        for (Integer index = 0; index < 200; index++) {
            rows.add(
                new Map<Schema.SObjectField, Object>{
                    PW_Assignment__c.PW_Shift__c => shiftIds[Math.mod(index, 10)],
                    PW_Assignment__c.PW_Contact__c => people[index].Id,
                    PW_Assignment__c.PW_Status__c => 'Completed',
                    PW_Assignment__c.PW_Hours__c => 1
                }
            );
        }
        PW_TestDataFactoryScheduling.assignment().insertRows(rows);
        System.runAs(andy) {
            Test.startTest();
            new PW_InsightsSnapshotsService().takeSnapshots(YESTERDAY);
            Assert.isTrue(Limits.getQueries() <= 12, 'At most 12 queries: ' + Limits.getQueries());
            Assert.isTrue(Limits.getDmlStatements() <= 2, 'At most 2 DML: ' + Limits.getDmlStatements());
            Assert.isTrue(Limits.getCpuTime() <= 9000, 'At most 9 seconds of CPU: ' + Limits.getCpuTime());
            Test.stopTest();
        }
        Decimal filled = 0;
        for (PW_Metric_Snapshot__c row : saved('Day', YESTERDAY, 'Shifts Filled')) {
            filled += row.PW_Program__c == null ? 0 : row.PW_Value__c;
        }
        Assert.isTrue(filled == 200, 'Program rows add up to the places filled: ' + filled);
    }

    @IsTest
    static void countsLapsedAndRetainedPeople() {
        User andy = admin();
        Integer lapseDays = PW_Settings__mdt.getInstance('Default')?.PW_Lapse_Days__c?.intValue();
        lapseDays = lapseDays == null ? 120 : lapseDays;
        PW_TestDataFactory.createContacts(
            new List<Map<Schema.SObjectField, Object>>{
                new Map<Schema.SObjectField, Object>{
                    Contact.PW_First_Service_Date__c => YESTERDAY.addYears(-2),
                    Contact.PW_Last_Shift_Date__c => YESTERDAY.addDays(-lapseDays)
                },
                new Map<Schema.SObjectField, Object>{
                    Contact.PW_First_Service_Date__c => YESTERDAY.addYears(-2),
                    Contact.PW_Last_Shift_Date__c => YESTERDAY
                }
            }
        );
        System.runAs(andy) {
            new PW_InsightsSnapshotsService().takeSnapshots(YESTERDAY);
        }
        Assert.isTrue(saved('Day', YESTERDAY, 'Lapsed People')[0].PW_Value__c == 1, 'One person lapsed yesterday');
        Assert.isTrue(saved('Day', YESTERDAY, 'Retention Rate')[0].PW_Value__c == 50, 'One of two came back');
    }
}
