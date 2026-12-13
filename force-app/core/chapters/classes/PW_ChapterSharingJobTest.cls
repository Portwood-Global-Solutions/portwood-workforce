@IsTest(testFor='ApexClass:PW_ChapterSharingJob')
private class PW_ChapterSharingJobTest {
    @IsTest
    static void theNightlyPassSharesChapterRecords() {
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
        System.runAs(PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Admin' })) {
            for (Integer step = 0; step <= 5; step++) {
                Assert.isNotNull(new PW_ChapterSharingJob(step, null).start(null), 'Step ' + step + ' has a query');
            }
            new PW_ChapterSharingJob(5, null).finish(null);
            Test.startTest();
            String jobId = System.schedule('PW Chapter Sharing Test', '0 30 2 * * ?', new PW_ChapterSharingJob());
            Test.stopTest();
            Assert.isNotNull(jobId, 'The nightly pass can be scheduled');
        }
    }

    @IsTest
    static void theQueuedPassBringsMembersInStep() {
        User casey = PW_TestDataFactory.createUser(
            'Minimum Access - Salesforce',
            new List<String>{ 'PW_Chapter_Coordinator' }
        );
        User runner = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Admin' });
        PW_Chapter__c north;
        System.runAs(runner) {
            north = PW_TestDataFactoryPrograms.chapter().put('PW_Coordinator__c', casey.Id).insertOne();
        }
        System.runAs(runner) {
            new PW_ChaptersSharingService().recalculateSharing(new List<Id>{ north.Id });
        }
        System.runAs(runner) {
            Test.startTest();
            new PW_ChapterSharingJob(0, new List<Id>{ north.Id }).execute((QueueableContext) null);
            Test.stopTest();
        }
        Assert.areEqual(
            1,
            [
                SELECT COUNT()
                FROM GroupMember
                WHERE UserOrGroupId = :casey.Id AND Group.DeveloperName LIKE 'PW_Chapter_%'
            ],
            'Casey is in North\'s group'
        );
    }
}
