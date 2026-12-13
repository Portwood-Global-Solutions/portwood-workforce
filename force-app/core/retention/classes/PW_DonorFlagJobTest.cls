/**
 * Tests for PW_DonorFlagJob: it runs Sunday at 05:00 and flags donors 200 volunteers a pass.
 */
@IsTest(testFor='ApexClass:PW_DonorFlagJob')
private class PW_DonorFlagJobTest {
    @IsTest
    static void onePassRuns() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            PW_TestDataFactory.contact()
                .put('PW_Is_Donor__c', true)
                .put('PW_Volunteer_Status__c', 'Active')
                .put('PW_Last_Shift_Date__c', Date.today().addDays(-400))
                .insertOne();
            Test.startTest();
            System.enqueueJob(new PW_DonorFlagJob.Pass((Id) null));
            Test.stopTest();
            Assert.areEqual(
                1,
                [SELECT COUNT() FROM Contact WHERE PW_Is_Donor__c = FALSE WITH SYSTEM_MODE],
                'The pass ran'
            );
        }
    }

    @IsTest
    static void itIsScheduled() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            PW_DonorFlagJob job = new PW_DonorFlagJob();
            Assert.areEqual('0 0 5 ? * SUN', job.cronExpression(), 'Sunday at 05:00');
            Test.startTest();
            Id triggerId = System.schedule('PW_DonorFlagJob test', job.cronExpression(), job);
            Test.stopTest();
            Assert.areEqual(
                5,
                [SELECT NextFireTime FROM CronTrigger WHERE Id = :triggerId WITH SYSTEM_MODE].NextFireTime.hour(),
                'Fires at the hour'
            );
        }
    }
}
