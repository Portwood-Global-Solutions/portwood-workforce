@IsTest(testFor='ApexClass:PW_ChaptersCoreSelector')
private class PW_ChaptersCoreSelectorTest {
    private static User userWith(List<String> accessNames) {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', accessNames);
    }

    @IsTest
    static void readsChaptersAndTheirNumbersAsStaff() {
        User casey = userWith(new List<String>{ 'PW_Chapter_Coordinator' });
        System.runAs(userWith(new List<String>{ 'PW_Coordinator' })) {
            PW_Chapter__c north = PW_TestDataFactoryPrograms.chapter().put('PW_Coordinator__c', casey.Id).insertOne();
            PW_TestDataFactory.contact().put('PW_Chapter__c', north.Id).insertMany(2);
            PW_TestDataFactoryPrograms.program().put('PW_Chapter__c', north.Id).insertMany(1);
            Set<Id> chapterIds = new Set<Id>{ north.Id };
            List<Datetime> thisYear = new List<Datetime>{ Datetime.now().addDays(-1), Datetime.now().addDays(1) };
            PW_ChaptersCoreSelector selector = new PW_ChaptersCoreSelector();

            Assert.isTrue(selector.usersById(new Set<Id>{ casey.Id }).get(casey.Id).IsActive, 'Casey is read');
            Assert.areEqual(
                casey.Id,
                selector.chaptersById(chapterIds).get(north.Id).PW_Coordinator__c,
                'North is read'
            );
            Assert.areEqual(1, selector.scorecardChapters(null).size(), 'Every chapter is read');
            Assert.areEqual(1, selector.scorecardChapters(casey.Id).size(), 'Casey\'s chapter is read');
            Assert.areEqual(2, selector.volunteerCounts(chapterIds).get(north.Id), 'Two volunteers');
            Assert.areEqual(1, selector.programCounts(chapterIds).get(north.Id), 'One program');
            Assert.isTrue(selector.approvedHours(chapterIds, thisYear).isEmpty(), 'No hours yet');
            Assert.isTrue(selector.shiftFill(chapterIds, thisYear).isEmpty(), 'No shifts yet');
        }
    }

    @IsTest
    static void readsNothingWithoutAccess() {
        Boolean refused = false;
        System.runAs(userWith(new List<String>())) {
            try {
                new PW_ChaptersCoreSelector().programCounts(new Set<Id>());
            } catch (QueryException error) {
                refused = true;
            }
        }
        Assert.isTrue(refused, 'A user with no Portwood access cannot count programs');
    }
}
