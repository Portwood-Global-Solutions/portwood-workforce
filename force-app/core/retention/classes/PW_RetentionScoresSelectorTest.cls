/**
 * Tests for PW_RetentionScoresSelector: the chapter filter, empty answers, and paging volunteers.
 */
@IsTest(testFor='ApexClass:PW_RetentionScoresSelector')
private class PW_RetentionScoresSelectorTest {
    @IsTest
    static void atRiskFiltersByChapterAndQueriesAnswerEmptyWithNoData() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            PW_Chapter__c north = PW_TestDataFactoryPrograms.chapter().insertOne();
            Contact inside = PW_TestDataFactory.contact()
                .put('PW_Lapse_Risk__c', 'High')
                .put('PW_Chapter__c', north.Id)
                .insertOne();
            PW_TestDataFactory.contact().put('PW_Lapse_Risk__c', 'High').insertOne();
            PW_RetentionScoresSelector selector = new PW_RetentionScoresSelector();
            PW_RiskFilterDto filter = new PW_RiskFilterDto();
            filter.chapterId = north.Id;
            filter.limitCount = 10;
            List<Contact> found = selector.atRisk(new Set<String>{ 'High' }, filter);
            Assert.areEqual(1, found.size(), 'Only the chapter');
            Assert.areEqual(inside.Id, found[0].Id, 'The person in it');
            Set<Id> ids = new Set<Id>{ inside.Id };
            Assert.isTrue(selector.lastTimeEntry(ids).isEmpty(), 'No time entries');
            Assert.isTrue(selector.lastCompletedShift(ids).isEmpty(), 'No shifts');
            Assert.isTrue(selector.cancellationsSince(ids, Datetime.now().addDays(-1)).isEmpty(), 'No cancellations');
        }
    }

    @IsTest
    static void volunteersArePagedById() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            List<Map<Schema.SObjectField, Object>> rows = new List<Map<Schema.SObjectField, Object>>();
            for (Integer index = 0; index < 3; index++) {
                rows.add(
                    new Map<Schema.SObjectField, Object>{
                        Contact.LastName => 'Page ' + index,
                        Contact.PW_Volunteer_Status__c => 'Active'
                    }
                );
            }
            PW_TestDataFactory.createContacts(rows);
            PW_RetentionScoresSelector selector = new PW_RetentionScoresSelector();
            List<Contact> first = selector.volunteersAfter(null);
            Assert.areEqual(3, first.size(), 'All three');
            Assert.areEqual(2, selector.volunteersAfter(first[0].Id).size(), 'The two after the first');
        }
    }
}
