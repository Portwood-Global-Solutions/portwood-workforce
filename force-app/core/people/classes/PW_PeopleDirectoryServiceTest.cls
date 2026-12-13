/**
 * Tests for PW_PeopleDirectoryService against the PPL-001 scenarios in score/acceptance/ppl.feature.
 * Contacts have no Account, so each is visible to its owner; the tests give them to the staff user
 * who searches, the way chapter sharing gives a chapter's people to its staff.
 */
@IsTest(testFor='ApexClass:PW_PeopleDirectoryService, ApexClass:PW_PeopleDirectorySelector')
private class PW_PeopleDirectoryServiceTest {
    private static User staff(String accessName) {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ accessName });
    }

    // Each row is first name, last name, email, and an optional chapter Id; the owner owns them all.
    private static List<Contact> people(User owner, List<List<String>> rows) {
        List<Map<SObjectField, Object>> values = new List<Map<SObjectField, Object>>();
        for (List<String> row : rows) {
            values.add(
                new Map<SObjectField, Object>{
                    Contact.FirstName => row[0],
                    Contact.LastName => row[1],
                    Contact.Email => row[2],
                    Contact.OwnerId => owner.Id,
                    Contact.PW_Chapter__c => row.size() > 3 ? row[3] : null
                }
            );
        }
        return PW_TestDataFactory.createContacts(values);
    }

    private static PW_PeopleQueryDto query(String text, Integer pageSize, Integer pageNumber) {
        PW_PeopleQueryDto query = new PW_PeopleQueryDto();
        query.text = text;
        query.pageSize = pageSize;
        query.pageNumber = pageNumber;
        return query;
    }

    private static List<String> names(PW_PeoplePageDto page) {
        List<String> found = new List<String>();
        for (PW_PersonSummaryDto person : page.people) {
            found.add(person.name);
        }
        return found;
    }

    private static String refusal(PW_PeopleQueryDto query) {
        try {
            PW_PeopleServices.directory().listPeople(query);
            return null;
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
    }

    @IsTest
    static void findsPeopleByPartOfANameOrAnEmail() {
        User coordinator = staff('PW_Coordinator');
        people(
            coordinator,
            new List<List<String>>{
                new List<String>{ 'Ana', 'Ruiz', 'ana@example.org' },
                new List<String>{ 'Ben', 'Ruiz', 'ben@example.org' },
                new List<String>{ 'Cara', 'Lee', 'cara.ruiz@example.org' },
                new List<String>{ 'Dev', 'Moe', 'dev@example.org' }
            }
        );
        System.runAs(coordinator) {
            Test.startTest();
            PW_PeoplePageDto page = PW_PeopleServices.directory().listPeople(query(' ruiz ', null, null));
            Test.stopTest();
            Assert.areEqual(
                new List<String>{ 'Cara Lee', 'Ana Ruiz', 'Ben Ruiz' },
                names(page),
                'By last name, then first name'
            );
            Assert.areEqual(1, page.pageNumber, 'A blank page number is the first page');
            Assert.isFalse(page.hasMore, 'There is no second page');
            PW_PersonSummaryDto cara = page.people[0];
            Assert.areEqual('cara.ruiz@example.org', cara.email, 'The email comes back');
            Assert.isNotNull(cara.contactId, 'The Contact Id comes back');
            Assert.isNull(cara.chapterName, 'Cara has no chapter');
            Assert.areEqual(
                new Set<String>{ 'contactId', 'name', 'email', 'volunteerStatus', 'chapterName' },
                ((Map<String, Object>) JSON.deserializeUntyped(JSON.serialize(cara))).keySet(),
                'Only the allow-listed fields'
            );
        }
    }

    @IsTest
    static void peopleComeAPageAtATime() {
        User coordinator = staff('PW_Coordinator');
        List<List<String>> rows = new List<List<String>>();
        for (Integer i = 0; i < 30; i++) {
            rows.add(
                new List<String>{ 'Person ' + String.valueOf(i).leftPad(2, '0'), 'Smith', 'smith' + i + '@example.org' }
            );
        }
        people(coordinator, rows);
        System.runAs(coordinator) {
            PW_PeoplePageDto first = PW_PeopleServices.directory().listPeople(query('smith', 25, 1));
            PW_PeoplePageDto second = PW_PeopleServices.directory().listPeople(query('smith', 25, 2));
            Assert.areEqual(25, first.people.size(), 'The first page has 25');
            Assert.isTrue(first.hasMore, 'Another page exists');
            Assert.areEqual(5, second.people.size(), 'The second page has the other 5');
            Assert.areEqual(2, second.pageNumber, 'The answer names its page');
            Assert.isFalse(second.hasMore, 'No third page');
            Assert.areEqual('Person 25 Smith', second.people[0].name, 'Page 2 starts where page 1 stopped');
        }
    }

    @IsTest
    static void refusesAShortTextOrABadPage() {
        System.runAs(staff('PW_Coordinator')) {
            String validation = PW_Exception.LABEL_VALIDATION;
            Assert.areEqual(validation, refusal(query('a', null, null)), 'One letter is too short');
            Assert.areEqual(validation, refusal(query('  ', null, null)), 'Blank is too short');
            Assert.areEqual(validation, refusal(null), 'No query is refused');
            Assert.areEqual(validation, refusal(query('x'.repeat(81), null, null)), 'Over 80 is too long');
            Assert.areEqual(validation, refusal(query('ruiz', 0, null)), 'pageSize 0 is refused');
            Assert.areEqual(validation, refusal(query('ruiz', 51, null)), 'pageSize 51 is refused');
            Assert.areEqual(validation, refusal(query('ruiz', 25, 0)), 'pageNumber 0 is refused');
            Assert.areEqual(validation, refusal(query('ruiz', 50, 42)), 'A page past offset 2000 is refused');
            Assert.isNull(refusal(query('ru', 50, 41)), 'Two letters and offset 2000 are fine');
        }
    }

    @IsTest
    static void aChapterCoordinatorFindsOnlyTheirOwnChaptersPeople() {
        User chapterCoordinator = staff('PW_Chapter_Coordinator');
        Id north = PW_TestDataFactoryPrograms.chapter().put('Name', 'North').insertOne().Id;
        Id south = PW_TestDataFactoryPrograms.chapter().put('Name', 'South').insertOne().Id;
        people(
            chapterCoordinator,
            new List<List<String>>{ new List<String>{ 'Ana', 'Ruiz', 'ana@example.org', north } }
        );
        people(
            new User(Id = UserInfo.getUserId()),
            new List<List<String>>{ new List<String>{ 'Ben', 'Ruiz', 'ben@example.org', south } }
        );
        System.runAs(chapterCoordinator) {
            PW_PeoplePageDto page = PW_PeopleServices.directory().listPeople(query('ruiz', null, null));
            Assert.areEqual(new List<String>{ 'Ana Ruiz' }, names(page), 'Ben belongs to another chapter');
            Assert.areEqual('North', page.people[0].chapterName, 'The chapter name comes back');
        }
    }

    @IsTest
    static void aChapterIdListsOnlyThatChapter() {
        User coordinator = staff('PW_Coordinator');
        Id north = PW_TestDataFactoryPrograms.chapter().put('Name', 'North').insertOne().Id;
        Id south = PW_TestDataFactoryPrograms.chapter().put('Name', 'South').insertOne().Id;
        people(
            coordinator,
            new List<List<String>>{
                new List<String>{ 'Ana', 'Ruiz', 'ana@example.org', north },
                new List<String>{ 'Ben', 'Ruiz', 'ben@example.org', south }
            }
        );
        System.runAs(coordinator) {
            PW_PeopleQueryDto onlySouth = query('ruiz', null, null);
            onlySouth.chapterId = south;
            Assert.areEqual(
                new List<String>{ 'Ben Ruiz' },
                names(PW_PeopleServices.directory().listPeople(onlySouth)),
                'Only South'
            );
        }
    }

    @IsTest
    static void aUserWithNoStaffAccessFindsNoOne() {
        User nobody = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        people(nobody, new List<List<String>>{ new List<String>{ 'Ana', 'Ruiz', 'ana@example.org' } });
        System.runAs(nobody) {
            PW_PeoplePageDto page = PW_PeopleServices.directory().listPeople(query('ruiz', null, null));
            Assert.isTrue(page.people.isEmpty(), 'No one is found');
            Assert.isFalse(page.hasMore, 'No more pages');
        }
    }

    @IsTest
    static void percentAndUnderscoreMatchThemselves() {
        User coordinator = staff('PW_Coordinator');
        people(
            coordinator,
            new List<List<String>>{
                new List<String>{ 'Ana', 'Ruiz', 'a_b@example.org' },
                new List<String>{ 'Ben', 'Ruiz', 'axb@example.org' },
                new List<String>{ 'Cy', 'Lee', 'c%d@example.org' }
            }
        );
        System.runAs(coordinator) {
            Assert.areEqual(
                new List<String>{ 'Ana Ruiz' },
                names(PW_PeopleServices.directory().listPeople(query('a_b', null, null))),
                '_ is not a wildcard'
            );
            Assert.areEqual(
                new List<String>{ 'Cy Lee' },
                names(PW_PeopleServices.directory().listPeople(query('c%d', null, null))),
                '% is not a wildcard'
            );
            Assert.areEqual(
                'a\\_b\\%c\\\\',
                PW_PeopleDirectoryService.escapeLike('a_b%c\\'),
                'Wildcards and backslashes are escaped'
            );
        }
    }

    @IsTest
    static void searching200PeopleStaysWithinBudget() {
        User coordinator = staff('PW_Coordinator');
        List<List<String>> rows = new List<List<String>>();
        for (Integer i = 0; i < 200; i++) {
            rows.add(new List<String>{ 'Vol', 'Unteer' + i, 'vol' + i + '@example.org' });
        }
        people(coordinator, rows);
        System.runAs(coordinator) {
            Test.startTest();
            PW_PeoplePageDto page = PW_PeopleServices.directory().listPeople(query('example.org', null, null));
            Integer queries = Limits.getQueries();
            Integer rowsRead = Limits.getQueryRows();
            Integer dml = Limits.getDmlStatements();
            Test.stopTest();
            Assert.areEqual(25, page.people.size(), 'One page of 25');
            Assert.isTrue(page.hasMore, 'More pages exist');
            Assert.areEqual(1, queries, 'One SOQL query');
            Assert.isTrue(rowsRead <= 51, 'At most 51 rows, read ' + rowsRead);
            Assert.areEqual(0, dml, 'No DML');
        }
    }

    @IsTest
    static void theRegistryHandsOutTheService() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Assert.isInstanceOfType(
                PW_PeopleServices.directory(),
                PW_PeopleDirectoryService.class,
                'The built service, not the stub'
            );
        }
    }
}
