/**
 * Tests for PW_RetentionPurgeJob: it runs nightly at 05:00 and purges a full page in one pass.
 */
@IsTest(testFor='ApexClass:PW_RetentionPurgeJob')
private class PW_RetentionPurgeJobTest {
    private static User admin() {
        return new User(Id = UserInfo.getUserId());
    }

    @IsTest
    static void onePassPurges200OldMessages() {
        System.runAs(admin()) {
            PW_DataRequestsCareService.settingsOverride = new PW_Settings__mdt(PW_Message_Retention_Days__c = 730);
            PW_TestDataFactoryEngagement.message().put('PW_Sent_At__c', Datetime.now().addDays(-800)).insertMany(200);
            Test.startTest();
            System.enqueueJob(new PW_RetentionPurgeJob.Pass());
            Test.stopTest();
            Assert.areEqual(0, [SELECT COUNT() FROM PW_Message__c WITH SYSTEM_MODE], 'All 200 are gone');
        }
    }

    @IsTest
    static void aPassWithLittleLeftSaysSo() {
        System.runAs(admin()) {
            PW_DataRequestsCareService.settingsOverride = new PW_Settings__mdt();
            Assert.isFalse(PW_RetentionPurgeJob.purgeOnePage(), 'Nothing filled a page');
        }
    }

    @IsTest
    static void itIsScheduledNightlyAtFive() {
        System.runAs(admin()) {
            PW_RetentionPurgeJob job = new PW_RetentionPurgeJob();
            Assert.areEqual('0 0 5 * * ?', job.cronExpression(), 'Nightly at 05:00');
            Test.startTest();
            Id triggerId = System.schedule('PW retention purge test', job.cronExpression(), job);
            Test.stopTest();
            Assert.areEqual(
                5,
                [SELECT NextFireTime FROM CronTrigger WHERE Id = :triggerId WITH SYSTEM_MODE].NextFireTime.hour(),
                'Fires at five'
            );
        }
    }
}
