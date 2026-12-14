/**
 * Tests for PW_PeopleDirectorySelector: the search query, its order and paging, and user mode.
 */
@IsTest(testFor='ApexClass:PW_PeopleDirectorySelector')
private class PW_PeopleDirectorySelectorTest {
    private static List<Contact> smiths(Integer count, Id chapterId) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Integer i = 0; i < count; i++) {
            rows.add(
                new Map<SObjectField, Object>{
                    Contact.FirstName => 'Person ' + String.valueOf(i).leftPad(2, '0'),
                    Contact.LastName => 'Smith',
                    Contact.Email => 'smith' +
                    i +
                    '@example.org',
                    Contact.PW_Chapter__c => chapterId
                }
            );
        }
        return PW_TestDataFactory.createContacts(rows);
    }

    @IsTest
    static void selectsAPageInNameOrder() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            smiths(5, null);
            List<Contact> page = new PW_PeopleDirectorySelector()
                .selectMatching('%smith%', null, new PW_PeopleDirectorySelector.Window(2, 1));
            Assert.areEqual(2, page.size(), 'LIMIT applies');
            Assert.areEqual('Person 01 Smith', page[0].Name, 'OFFSET skips the first');
            Assert.areEqual(
                0,
                new PW_PeopleDirectorySelector()
                    .selectMatching('%nobody%', null, new PW_PeopleDirectorySelector.Window(10, 0))
                    .size(),
                'No match, no rows'
            );
        }
    }

    @IsTest
    static void filtersToOneChapter() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Id north = PW_TestDataFactoryPrograms.chapter().put('Name', 'North').insertOne().Id;
            smiths(2, north);
            smiths(3, null);
            List<Contact> found = new PW_PeopleDirectorySelector()
                .selectMatching('%example.org%', north, new PW_PeopleDirectorySelector.Window(10, 0));
            Assert.areEqual(2, found.size(), 'Only North');
            Assert.areEqual('North', found[0].PW_Chapter__r.Name, 'The chapter name is read');
        }
    }

    @IsTest
    static void runsInUserMode() {
        User nobody = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        smiths(1, null);
        System.runAs(nobody) {
            try {
                new PW_PeopleDirectorySelector()
                    .selectMatching('%smith%', null, new PW_PeopleDirectorySelector.Window(10, 0));
                Assert.fail('A user who may not read Contacts is refused');
            } catch (QueryException error) {
                Assert.isNotNull(error.getMessage(), 'User mode refuses the query');
            }
        }
    }
}
