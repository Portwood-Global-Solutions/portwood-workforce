@IsTest(testFor='ApexClass:PW_ChapterSharingJob')
private class PW_ChapterSharingJobTest {
    @IsTest
    static void theNightlyPassSharesChapterRecords() {
        PW_ChaptersSharingService.chaptersOnOverride = true;
        System.runAs(PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Admin' })) {
            PW_Chapter__c north = PW_TestDataFactoryPrograms.chapter().insertOne();
            new PW_ChaptersSharingService().recalculateSharing(new List<Id>{ north.Id });
            PW_TestDataFactoryPrograms.program().put('PW_Chapter__c', north.Id).insertMany(3);
            Test.startTest();
            Database.executeBatch(new PW_ChapterSharingJob(), 200);
            Test.stopTest();
        }
        Assert.areEqual(
            3,
            [SELECT COUNT() FROM PW_Program__Share WHERE RowCause = 'PW_Chapter_Member__c'],
            'Each program is shared with North'
        );
    }

    @IsTest
    static void everyStepFindsItsRecordsAndTheScheduleStartsThePass() {
        PW_ChaptersSharingService.chaptersOnOverride = true;
        System.runAs(PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Admin' })) {
            for (Integer step = 0; step <= 5; step++) {
                Assert.isNotNull(new PW_ChapterSharingJob(step).start(null), 'Step ' + step + ' has a query');
            }
            new PW_ChapterSharingJob(5).finish(null);
            Test.startTest();
            PW_ChapterSharingJob nightly = new PW_ChapterSharingJob();
            Assert.areEqual('0 30 2 * * ?', nightly.cronExpression(), 'The pass runs nightly at 02:30');
            String jobId = System.schedule('PW Chapter Sharing Test', nightly.cronExpression(), nightly);
            Test.stopTest();
            Assert.isNotNull(jobId, 'The nightly pass can be scheduled');
        }
    }
}
