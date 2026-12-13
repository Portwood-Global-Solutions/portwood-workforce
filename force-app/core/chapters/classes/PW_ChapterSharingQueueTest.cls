@IsTest(testFor='ApexClass:PW_ChapterSharingQueue')
private class PW_ChapterSharingQueueTest {
    @IsTest
    static void eachCallQueuesItsOwnRun() {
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
            Assert.areEqual(1, sharing.queueSharing(new List<Id>{ programs[200] }), 'A second call queues its own run');
            Assert.areEqual(0, sharing.queueSharing(null), 'No records, nothing queued');
            Assert.areEqual(0, Limits.getQueries(), 'queueSharing reads nothing');
            Assert.areEqual(0, Limits.getDmlStatements(), 'queueSharing writes nothing');
            Assert.areEqual(2, Limits.getQueueableJobs(), 'One run per call');
            Test.stopTest();
        }
        Assert.areEqual(
            201,
            [SELECT COUNT() FROM PW_Program__Share WHERE RowCause = 'PW_Chapter_Member__c'],
            'Every queued program is shared'
        );
    }

    @IsTest
    static void aRunThatCannotShareIsLogged() {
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

    @IsTest
    static void withNoQueueableLeftACallQueuesNothingAndDoesNotThrow() {
        System.runAs(PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Admin' })) {
            PW_ChaptersSharingService.chaptersOnOverride = true;
            List<Id> tutoring = new List<Id>{ PW_TestDataFactoryPrograms.program().insertOne().Id };
            PW_IChaptersSharingService sharing = new PW_ChaptersSharingService();
            Integer calls = 0;
            while (Limits.getQueueableJobs() < Limits.getLimitQueueableJobs() && calls < 100) {
                sharing.queueSharing(tutoring);
                calls++;
            }
            Assert.areEqual(0, sharing.queueSharing(tutoring), 'No Queueable is left, so nothing is queued');
            Assert.areEqual(
                Limits.getLimitQueueableJobs(),
                Limits.getQueueableJobs(),
                'No job beyond the limit was queued'
            );
        }
    }
}
