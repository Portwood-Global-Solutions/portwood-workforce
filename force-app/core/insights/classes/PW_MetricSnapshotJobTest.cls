/**
 * Tests for PW_MetricSnapshotJob: it is a catalog job that runs nightly at 3:30, lists the days in
 * its range, and takes each day's snapshots.
 */
@IsTest(testFor='ApexClass:PW_MetricSnapshotJob')
private class PW_MetricSnapshotJobTest {
    @IsTest
    static void isANightlyCatalogJob() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            PW_MetricSnapshotJob job = new PW_MetricSnapshotJob();
            Assert.areEqual('0 30 3 * * ?', job.cronExpression(), 'Nightly at 3:30');
            Boolean listed = false;
            for (PW_JobCatalog.Entry entry : PW_JobCatalog.entries()) {
                listed = listed || entry.className == 'PW_MetricSnapshotJob';
            }
            Assert.isTrue(listed, 'The setup assistant lists it');
            List<Date> days = (List<Date>) new PW_MetricSnapshotJob(Date.today().addDays(-3), Date.today().addDays(-1))
                .start(null);
            Assert.areEqual(3, days.size(), 'Every day in the range');
            Assert.areEqual(Date.today().addDays(-3), days[0], 'From the first day');
        }
    }

    @IsTest
    static void theNightlyRunTakesYesterday() {
        Date yesterday = Date.today().addDays(-1);
        Datetime noon = Datetime.newInstance(yesterday, Time.newInstance(12, 0, 0, 0));
        PW_Shift__c shift = PW_TestDataFactoryScheduling.shift().withStart(noon).withEnd(noon.addHours(2)).insertOne();
        PW_TestDataFactoryScheduling.assignment().withShift(shift.Id).withStatus('Completed').withHours(2).insertOne();
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Test.startTest();
            new PW_MetricSnapshotJob().execute((SchedulableContext) null);
            Test.stopTest();
        }
        List<PW_Metric_Snapshot__c> rows = [
            SELECT PW_Value__c
            FROM PW_Metric_Snapshot__c
            WHERE
                PW_Period_Type__c = 'Day'
                AND PW_Period_Start__c = :yesterday
                AND PW_Metric__c = 'Hours'
                AND PW_Program__c = NULL
                AND PW_Chapter__c = NULL
            WITH SYSTEM_MODE
        ];
        Assert.areEqual(1, rows.size(), 'Yesterday\'s organization row');
        Assert.isTrue(rows[0].PW_Value__c == 2, 'Its hours');
    }
}
