/**
 * Tests for PW_LifecycleJob: it runs every night at 04:30 and moves volunteers each night.
 */
@IsTest(testFor='ApexClass:PW_LifecycleJob')
private class PW_LifecycleJobTest {
    @IsTest
    static void onePassRuns() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            PW_TestDataFactory.contact()
                .put('PW_Volunteer_Status__c', 'Active')
                .put('PW_Last_Shift_Date__c', Date.today().addDays(-400))
                .insertOne();
            Test.startTest();
            System.enqueueJob(new PW_LifecycleJob.Pass(Date.today()));
            Test.stopTest();
            Assert.areEqual(
                1,
                [SELECT COUNT() FROM Contact WHERE PW_Volunteer_Status__c = 'Inactive' WITH SYSTEM_MODE],
                'The pass ran'
            );
        }
    }

    @IsTest
    static void itIsScheduled() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            PW_LifecycleJob job = new PW_LifecycleJob();
            Assert.areEqual('0 30 4 * * ?', job.cronExpression(), 'every night at 04:30');
            Test.startTest();
            Id triggerId = System.schedule('PW_LifecycleJob test', job.cronExpression(), job);
            Test.stopTest();
            Assert.areEqual(
                4,
                [SELECT NextFireTime FROM CronTrigger WHERE Id = :triggerId WITH SYSTEM_MODE].NextFireTime.hour(),
                'Fires at the hour'
            );
        }
    }
}
