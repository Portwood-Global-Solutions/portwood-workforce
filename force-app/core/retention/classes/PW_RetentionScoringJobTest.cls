/**
 * Tests for PW_RetentionScoringJob: it runs Sunday at 04:00 and scores 200 volunteers a pass.
 */
@IsTest(testFor='ApexClass:PW_RetentionScoringJob')
private class PW_RetentionScoringJobTest {
    @IsTest
    static void onePassRuns() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            PW_TestDataFactory.contact()
                .put('PW_Volunteer_Status__c', 'Active')
                .put('PW_Last_Shift_Date__c', Date.today().addDays(-400))
                .insertOne();
            Test.startTest();
            System.enqueueJob(new PW_RetentionScoringJob.Pass((Id) null));
            Test.stopTest();
            Assert.areEqual(
                1,
                [SELECT COUNT() FROM Contact WHERE PW_Lapse_Risk__c = 'Low' WITH SYSTEM_MODE],
                'The pass ran'
            );
        }
    }

    @IsTest
    static void itIsScheduled() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            PW_RetentionScoringJob job = new PW_RetentionScoringJob();
            Assert.areEqual('0 0 4 ? * SUN', job.cronExpression(), 'Sunday at 04:00');
            Test.startTest();
            Id triggerId = System.schedule('PW_RetentionScoringJob test', job.cronExpression(), job);
            Test.stopTest();
            Assert.areEqual(
                4,
                [SELECT NextFireTime FROM CronTrigger WHERE Id = :triggerId WITH SYSTEM_MODE].NextFireTime.hour(),
                'Fires at the hour'
            );
        }
    }
}
