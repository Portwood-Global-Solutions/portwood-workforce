@IsTest(testFor='ApexClass:PW_ChapterStaffSyncJob')
private class PW_ChapterStaffSyncJobTest {
    private static User userWith(String accessName) {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ accessName });
    }

    @IsTest
    static void theSyncBringsEveryChangedChapterGroupInStep() {
        PW_ChaptersSharingService.chaptersOnOverride = true;
        User sam = userWith('PW_Shift_Lead');
        User runner = userWith('PW_Admin');
        List<Id> chapterIds;
        List<Id> firstBatch;
        System.runAs(runner) {
            chapterIds = new List<Id>(
                new Map<Id, PW_Chapter__c>(PW_TestDataFactoryPrograms.chapter().insertMany(201)).keySet()
            );
            firstBatch = new List<Id>();
            for (Integer index = 0; index < 200; index++) {
                firstBatch.add(chapterIds[index]);
            }
            new PW_ChaptersSharingService().recalculateSharing(firstBatch);
            new PW_ChaptersSharingService().recalculateSharing(new List<Id>{ chapterIds[200] });
        }
        System.runAs(runner) {
            Test.startTest();
            Assert.areEqual(200, PW_ChapterStaffSyncJob.queue(new Set<Id>(firstBatch)), 'Queued');
            Assert.areEqual(
                0,
                PW_ChapterStaffSyncJob.queue(new Set<Id>{ chapterIds[200] }),
                'A later save waits for the nightly run'
            );
            Assert.areEqual(1, Limits.getQueueableJobs(), 'One job per transaction');
            Test.stopTest();
        }
        Assert.areEqual(
            0,
            [SELECT COUNT() FROM GroupMember WHERE UserOrGroupId = :sam.Id AND Group.DeveloperName LIKE 'PW_Chapter_%'],
            'Sam is on no chapter staff yet'
        );
        Assert.isTrue(
            [SELECT COUNT() FROM GroupMember WHERE UserOrGroupId = :sam.Id AND Group.DeveloperName = 'PW_All_Staff'] ==
            1,
            'Sam, a shift lead, is in the all-staff group'
        );
    }

    @IsTest
    static void aChaptersNewStaffJoinItsGroup() {
        PW_ChaptersSharingService.chaptersOnOverride = true;
        User sam = userWith('PW_Shift_Lead');
        User runner = userWith('PW_Admin');
        PW_Chapter__c north;
        System.runAs(runner) {
            north = PW_TestDataFactoryPrograms.chapter().insertOne();
            new PW_ChaptersSharingService().recalculateSharing(new List<Id>{ north.Id });
        }
        System.runAs(runner) {
            Test.startTest();
            PW_TestDataFactoryPrograms.chapterStaff().withChapter(north.Id).withUser(sam.Id).insertOne();
            Test.stopTest();
        }
        Id groupId = (Id) [SELECT PW_Sharing_Group_Id__c FROM PW_Chapter__c WHERE Id = :north.Id]
        .PW_Sharing_Group_Id__c;
        Assert.areEqual(
            sam.Id,
            [SELECT UserOrGroupId FROM GroupMember WHERE GroupId = :groupId].UserOrGroupId,
            'Sam joins North\'s group'
        );
    }
}
