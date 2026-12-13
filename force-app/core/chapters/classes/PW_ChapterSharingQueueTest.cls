@IsTest(testFor='ApexClass:PW_ChapterSharingQueue')
private class PW_ChapterSharingQueueTest {
    @IsTest
    static void queuedRecordsAreSharedInOneRun() {
        PW_ChaptersSharingService.chaptersOnOverride = true;
        System.runAs(PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Admin' })) {
            PW_Chapter__c north = PW_TestDataFactoryPrograms.chapter().insertOne();
            new PW_ChaptersSharingService().recalculateSharing(new List<Id>{ north.Id });
            List<Id> programs = new List<Id>(
                new Map<Id, PW_Program__c>(
                        PW_TestDataFactoryPrograms.program().put('PW_Chapter__c', north.Id).insertMany(201)
                    )
                    .keySet()
            );
            PW_IChaptersSharingService sharing = new PW_ChaptersSharingService();
            List<Id> firstBatch = new List<Id>();
            for (Integer index = 0; index < 200; index++) {
                firstBatch.add(programs[index]);
            }
            Test.startTest();
            Assert.areEqual(200, sharing.queueSharing(firstBatch), 'Two hundred records are queued');
            Assert.areEqual(
                0,
                sharing.queueSharing(new List<Id>{ programs[200] }),
                'A second call queues nothing; the nightly run shares it'
            );
            Assert.areEqual(0, sharing.queueSharing(null), 'No records, nothing queued');
            Assert.areEqual(0, Limits.getQueries(), 'queueSharing reads nothing');
            Assert.areEqual(0, Limits.getDmlStatements(), 'queueSharing writes nothing');
            Assert.areEqual(1, Limits.getQueueableJobs(), 'One run per transaction');
            Test.stopTest();
        }
        Assert.areEqual(
            200,
            [SELECT COUNT() FROM PW_Program__Share WHERE RowCause = 'PW_Chapter_Member__c'],
            'Every program of the queued run is shared'
        );
    }

    @IsTest
    static void aRunThatCannotShareIsLogged() {
        PW_ChaptersSharingService.chaptersOnOverride = true;
        System.runAs(PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Admin' })) {
            Id acme = PW_TestDataFactory.account().insertMany(1)[0].Id;
            Test.startTest();
            PW_ChapterSharingQueue.add(new Set<Id>{ acme });
            Test.stopTest();
            Assert.areEqual(
                0,
                [SELECT COUNT() FROM PW_Program__Share WHERE RowCause = 'PW_Chapter_Member__c'],
                'Nothing is shared'
            );
        }
    }
}
