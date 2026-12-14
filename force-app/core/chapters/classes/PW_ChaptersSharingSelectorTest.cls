@IsTest(testFor='ApexClass:PW_ChaptersSharingSelector')
private class PW_ChaptersSharingSelectorTest {
    @IsTest
    static void readsChaptersAndTheirGroups() {
        User casey = PW_TestDataFactory.createUser(
            'Minimum Access - Salesforce',
            new List<String>{ 'PW_Chapter_Coordinator' }
        );
        System.runAs(PW_TestDataFactory.createUser(
            'Minimum Access - Salesforce',
            new List<String>{ 'PW_Coordinator' }
        )) {
            PW_Chapter__c north = PW_TestDataFactoryPrograms.chapter()
                .put('PW_Coordinator__c', casey.Id)
                .put('PW_Sharing_Group_Id__c', casey.Id)
                .insertOne();
            PW_TestDataFactoryPrograms.chapter().put('PW_Sharing_Group_Id__c', 'not an Id').insertOne();
            PW_TestDataFactoryPrograms.chapter().insertOne();
            PW_ChaptersSharingSelector selector = new PW_ChaptersSharingSelector();

            List<PW_Chapter__c> found = selector.chaptersById(new Set<Id>{ north.Id });
            Assert.areEqual(1, found.size(), 'North is read');
            Assert.isTrue(found[0].PW_Coordinator__r.IsActive, 'Its coordinator is active');
            Assert.areEqual(
                new Map<Id, Id>{ north.Id => casey.Id },
                selector.groupByChapter(),
                'Only chapters with a group Id are mapped'
            );
        }
    }
}
