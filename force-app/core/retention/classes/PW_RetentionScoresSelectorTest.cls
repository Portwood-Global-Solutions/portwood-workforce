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
            Assert.isTrue(selector.lastCompletedShift(ids).isEmpty(), 'No shifts');
            PW_TestDataFactoryScheduling.timeEntry()
                .put('PW_Contact__c', inside.Id)
                .put('PW_Date__c', Date.today().addDays(-3))
                .insertOne();
            PW_Shift__c shift = PW_TestDataFactoryScheduling.shift()
                .put('PW_Start__c', Datetime.now().addDays(-2))
                .put('PW_End__c', Datetime.now().addDays(-2).addHours(2))
                .insertOne();
            PW_TestDataFactoryScheduling.assignment()
                .withShift(shift.Id)
                .withContact(inside.Id)
                .withStatus('Cancelled')
                .insertOne();
            Assert.areEqual(Date.today().addDays(-3), selector.lastTimeEntry(ids).get(inside.Id), 'The time entry');
            Assert.areEqual(
                1,
                selector.cancellationsSince(ids, Datetime.now().addDays(-10)).get(inside.Id),
                'One cancellation'
            );
        }
    }

    @IsTest
    static void giftSourcesSkipWhatIsNotInstalled() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Contact giver = PW_TestDataFactory.contact().insertOne();
            PW_RetentionScoresSelector.nonprofitCloudOverride = true;
            Map<String, Map<Id, Date>> bySource = new PW_RetentionScoresSelector()
                .lastGiftBySource(new Set<Id>{ giver.Id });
            Assert.isTrue(bySource.get('Portwood').isEmpty(), 'No Portwood gifts');
            Assert.isTrue(bySource.get('Nonprofit Cloud').isEmpty(), 'No account, so no Nonprofit Cloud gifts');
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
