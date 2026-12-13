@IsTest(testFor='ApexClass:PW_ChaptersCoreSystem')
private class PW_ChaptersCoreSystemTest {
    @IsTest
    static void readsAndReplacesFollowsForAPortalRequest() {
        PW_Chapter__c north = PW_TestDataFactoryPrograms.chapter().put('Name', 'North Chapter').insertOne();
        PW_Chapter__c lakeside = PW_TestDataFactoryPrograms.chapter().put('Name', 'Lakeside Chapter').insertOne();
        PW_Chapter__c closed = PW_TestDataFactoryPrograms.chapter().put('PW_Active__c', false).insertOne();
        Contact ana = PW_TestDataFactory.contact().insertMany(1)[0];
        PW_Chapter_Follow__c old = PW_TestDataFactoryPrograms.chapterFollow()
            .put('PW_Chapter__c', north.Id)
            .put('PW_Contact__c', ana.Id)
            .insertOne();
        System.runAs(PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>())) {
            Assert.areEqual(2, PW_ChaptersCoreSystem.activeChapters().size(), 'Only active chapters are read');
            Assert.areEqual(
                new Set<Id>{ north.Id },
                PW_ChaptersCoreSystem.activeChaptersById(new Set<Id>{ north.Id, closed.Id, ana.Id }).keySet(),
                'Only active chapter Ids pass'
            );
            Assert.areEqual(1, PW_ChaptersCoreSystem.followsOf(ana.Id).size(), 'Ana follows one chapter');
            PW_ChaptersCoreSystem.replaceFollows(
                new List<PW_Chapter_Follow__c>{ old },
                new List<PW_Chapter_Follow__c>{
                    new PW_Chapter_Follow__c(PW_Chapter__c = lakeside.Id, PW_Contact__c = ana.Id)
                }
            );
            PW_ChaptersCoreSystem.replaceFollows(new List<PW_Chapter_Follow__c>(), new List<PW_Chapter_Follow__c>());
            List<PW_Chapter_Follow__c> now = PW_ChaptersCoreSystem.followsOf(ana.Id);
            Assert.areEqual(1, now.size(), 'Ana still follows one chapter');
            Assert.areEqual('Lakeside Chapter', now[0].PW_Chapter__r.Name, 'It is Lakeside');
        }
    }
}
