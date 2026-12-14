@IsTest(testFor='ApexClass:PW_GroupsDirectoryService, ApexClass:PW_GroupsDirectorySelector')
private class PW_GroupsDirectoryServiceTest {
    private static final String VALIDATION = PW_Exception.LABEL_VALIDATION;
    private static final String NOT_AUTHORIZED = PW_Exception.LABEL_NOT_AUTHORIZED;
    private static final String NOT_FOUND = 'PW_Error_Not_Found';

    private static final PW_GroupsDirectoryService SERVICE = new PW_GroupsDirectoryService();

    // A user with these Portwood access names, or with none a user who cannot read groups at all.
    private static User userWith(List<String> accessNames) {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', accessNames);
    }

    private static User coordinator() {
        return userWith(new List<String>{ 'PW_Coordinator' });
    }

    private static Contact person(String firstName, String lastName, Decimal hoursThisYear) {
        return PW_TestDataFactory.contact()
            .put('FirstName', firstName)
            .put('LastName', lastName)
            .put('PW_Hours_This_Year__c', hoursThisYear)
            .insertMany(1)[0];
    }

    private static PW_Volunteer_Group__c groupNamed(String name, Id leaderId) {
        return PW_TestDataFactoryPeople.volunteerGroup()
            .put('Name', name)
            .put('PW_Leader__c', leaderId)
            .put('PW_Group_Type__c', 'Family')
            .insertMany(1)[0];
    }

    // Adds new Contacts to a group as Members, each with the given hours this year.
    private static void addMembers(Id groupId, Integer howMany, Decimal hoursEach) {
        List<Contact> people = PW_TestDataFactory.contact().put('PW_Hours_This_Year__c', hoursEach).insertMany(howMany);
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Contact member : people) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Group_Member__c.PW_Volunteer_Group__c => groupId,
                    PW_Group_Member__c.PW_Contact__c => member.Id,
                    PW_Group_Member__c.PW_Member_Type__c => 'Member'
                }
            );
        }
        PW_TestDataFactoryPeople.groupMember().insertRows(rows);
    }

    // Fills the groups' Hours This Year, as the nightly roll-up does.
    private static void addUpHours(List<Id> groupIds) {
        PW_GroupsServices.rollup().recalculateGroupHours(groupIds);
    }

    private static PW_Group_Member__c member(Id groupId, Id contactId, String role) {
        return PW_TestDataFactoryPeople.groupMember()
            .withVolunteerGroup(groupId)
            .withContact(contactId)
            .put('PW_Member_Type__c', role)
            .insertMany(1)[0];
    }

    private static List<String> namesOf(List<PW_GroupViewDto> views) {
        List<String> names = new List<String>();
        for (PW_GroupViewDto view : views) {
            names.add(view.name);
        }
        return names;
    }

    // Runs one operation and answers the label key it was refused with, or null when it worked.
    private static String refusal(String operation, Object first, Object second) {
        try {
            if (operation == 'listGroups') {
                SERVICE.listGroups((String) first, (Id) second);
            } else {
                SERVICE.getGroup((Id) first);
            }
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    @IsTest
    static void listGroupsLargestFirstWithMemberCountsAndHours() {
        System.runAs(coordinator()) {
            PW_Volunteer_Group__c rivera = groupNamed('Rivera Family', person('Maria', 'Rivera', 0).Id);
            addMembers(rivera.Id, 4, 2.5);
            PW_Volunteer_Group__c acme = groupNamed('Acme Team', person('Pat', 'Morgan', 0).Id);
            addMembers(acme.Id, 12, 1);
            PW_Volunteer_Group__c bookClub = groupNamed('Book Club', null);
            addMembers(bookClub.Id, 2, null);
            addUpHours(new List<Id>{ rivera.Id, acme.Id, bookClub.Id });

            Test.startTest();
            List<PW_GroupViewDto> views = SERVICE.listGroups('Largest', null);
            Integer queries = Limits.getQueries();
            Integer dml = Limits.getDmlStatements();
            Integer rows = Limits.getQueryRows();
            Test.stopTest();

            Assert.areEqual(1, queries, 'A first page should take one SOQL query (budget 2)');
            Assert.areEqual(0, dml, 'listGroups should not write');
            Assert.areEqual(3, rows, 'The rows are the groups only: no Group Member rows (A35)');
            Assert.areEqual(
                new List<String>{ 'Acme Team', 'Rivera Family', 'Book Club' },
                namesOf(views),
                'Largest should put the most members first'
            );
            Assert.areEqual(12, views[0].memberCount, 'Acme should count 12 members');
            Assert.areEqual(4, views[1].memberCount, 'Rivera should count 4 members');
            Assert.areEqual(2, views[2].memberCount, 'Book Club should count 2 members');
            Assert.areEqual(12, views[0].hoursThisYear, 'Acme hours should be its Hours This Year');
            Assert.areEqual(10, views[1].hoursThisYear, 'Rivera hours should add up its members');
            Assert.areEqual(0, views[2].hoursThisYear, 'Members with no hours add nothing');
            Assert.areEqual('Maria Rivera', views[1].leaderName, 'Rivera should show its leader');
            Assert.isNull(views[2].leaderName, 'Book Club has no leader, so its leader name is blank');
            Assert.areEqual('Family', views[2].kind, 'The kind should come through');
        }
    }

    @IsTest
    static void listGroupsByNameAndNewestLeaveOutInactiveGroups() {
        System.runAs(coordinator()) {
            Id leaderId = person('Maria', 'Rivera', 0).Id;
            PW_Volunteer_Group__c oak = groupNamed('Oak Street Neighbors', leaderId);
            PW_Volunteer_Group__c acme = groupNamed('Acme Team', leaderId);
            PW_TestDataFactoryPeople.volunteerGroup()
                .put('Name', 'Closed Club')
                .put('PW_Active__c', false)
                .insertMany(1);
            Test.setCreatedDate(oak.Id, Datetime.now().addDays(-1));
            Test.setCreatedDate(acme.Id, Datetime.now().addDays(-2));

            Assert.areEqual(
                new List<String>{ 'Acme Team', 'Oak Street Neighbors' },
                namesOf(SERVICE.listGroups('Name', null)),
                'Name should sort A to Z and leave out inactive groups'
            );
            Assert.areEqual(
                new List<String>{ 'Oak Street Neighbors', 'Acme Team' },
                namesOf(SERVICE.listGroups('Newest', null)),
                'Newest should put the latest group first'
            );
        }
    }

    @IsTest
    static void listGroupsContinuesAfterTheLastGroupOfAnEarlierAnswer() {
        System.runAs(coordinator()) {
            Id leaderId = person('Maria', 'Rivera', 0).Id;
            PW_Volunteer_Group__c acme = groupNamed('Acme Team', leaderId);
            PW_Volunteer_Group__c book = groupNamed('Book Club', leaderId);
            PW_Volunteer_Group__c cedar = groupNamed('Cedar Family', leaderId);
            addMembers(acme.Id, 3, 0);
            addMembers(book.Id, 1, 0);
            addMembers(cedar.Id, 2, 0);
            Test.setCreatedDate(acme.Id, Datetime.now().addDays(-3));
            Test.setCreatedDate(book.Id, Datetime.now().addDays(-2));
            Test.setCreatedDate(cedar.Id, Datetime.now().addDays(-1));

            Test.startTest();
            List<String> afterAcme = namesOf(SERVICE.listGroups('Name', acme.Id));
            Assert.areEqual(2, Limits.getQueries(), 'A later page should take two SOQL queries (budget 2)');
            Test.stopTest();

            Assert.areEqual(
                new List<String>{ 'Book Club', 'Cedar Family' },
                afterAcme,
                'Name should continue after Acme'
            );
            Assert.areEqual(
                new List<String>{ 'Acme Team' },
                namesOf(SERVICE.listGroups('Newest', book.Id)),
                'Newest should continue after Book Club'
            );
            Assert.areEqual(
                new List<String>{ 'Book Club' },
                namesOf(SERVICE.listGroups('Largest', cedar.Id)),
                'Largest should continue after Cedar'
            );
            Assert.isTrue(SERVICE.listGroups('Name', cedar.Id).isEmpty(), 'Nothing comes after the last group');
        }
    }

    @IsTest
    static void listGroupsRefusesABadSortOrAnUnknownAnchor() {
        System.runAs(coordinator()) {
            Id contactId = person('Maria', 'Rivera', 0).Id;
            Id missingGroupId =
                PW_Volunteer_Group__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() +
                '000000000009';
            Assert.areEqual(VALIDATION, refusal('listGroups', null, null), 'A missing sort should be refused');
            Assert.areEqual(VALIDATION, refusal('listGroups', 'Oldest', null), 'An unknown sort should be refused');
            Assert.areEqual(
                VALIDATION,
                refusal('listGroups', 'Name', missingGroupId),
                'An anchor that is not a group should be refused'
            );
            Assert.areEqual(
                VALIDATION,
                refusal('listGroups', 'Name', contactId),
                'An anchor of another kind should be refused'
            );
        }
    }

    @IsTest
    static void listTwoHundredGroupsOf25InOneCall() {
        System.runAs(coordinator()) {
            List<PW_Volunteer_Group__c> groups = PW_TestDataFactoryPeople.volunteerGroup()
                .put('PW_Hours_This_Year__c', 50)
                .insertMany(200);
            List<Contact> people = PW_TestDataFactory.contact().put('PW_Hours_This_Year__c', 2).insertMany(25);
            List<Map<SObjectField, Object>> memberRows = new List<Map<SObjectField, Object>>();
            for (PW_Volunteer_Group__c each : groups) {
                for (Contact person : people) {
                    memberRows.add(
                        new Map<SObjectField, Object>{
                            PW_Group_Member__c.PW_Volunteer_Group__c => each.Id,
                            PW_Group_Member__c.PW_Contact__c => person.Id,
                            PW_Group_Member__c.PW_Member_Type__c => 'Member'
                        }
                    );
                }
            }
            PW_TestDataFactoryPeople.groupMember().insertRows(memberRows);

            Test.startTest();
            List<PW_GroupViewDto> views = SERVICE.listGroups('Name', null);
            Integer queries = Limits.getQueries();
            Integer dml = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            Integer rows = Limits.getQueryRows();
            Test.stopTest();

            Assert.areEqual(200, views.size(), 'All 200 groups should be listed');
            for (Integer index = 1; index < views.size(); index++) {
                Assert.isTrue(
                    views[index - 1].name.toLowerCase() <= views[index].name.toLowerCase(),
                    'The groups should be in name order'
                );
            }
            Assert.areEqual(1, queries, 'A first page of 200 should take one SOQL query (budget 2)');
            Assert.areEqual(0, dml, 'listGroups should not write');
            Assert.isTrue(cpu <= 1500, 'listGroups should stay within 1500 ms of CPU');
            Assert.areEqual(200, rows, 'The rows should be the 200 groups and no Group Member rows (budget 2001)');
            Assert.areEqual(25, views[0].memberCount, 'Each group should count its 25 members');
            Assert.areEqual(50, views[0].hoursThisYear, 'Each group should show its Hours This Year');
        }
    }

    @IsTest
    static void getGroupOpensTheGroupWithItsMembers() {
        System.runAs(coordinator()) {
            Contact maria = person('Maria', 'Rivera', 3);
            Contact leo = PW_TestDataFactory.contact()
                .withAge(10)
                .put('FirstName', 'Leo')
                .put('LastName', 'Rivera')
                .put('PW_Guardian__c', maria.Id)
                .insertMany(1)[0];
            Contact ana = person('Ana', 'Rivera', 2);
            PW_Volunteer_Group__c rivera = groupNamed('Rivera Family', maria.Id);
            member(rivera.Id, maria.Id, 'Leader');
            member(rivera.Id, leo.Id, 'Minor');
            member(rivera.Id, ana.Id, 'Member');
            PW_TestDataFactoryCompliance.waiverAcceptance().withContact(leo.Id).withStatus('Valid').insertMany(1);
            addUpHours(new List<Id>{ rivera.Id });

            Test.startTest();
            PW_GroupDetailDto detail = SERVICE.getGroup(rivera.Id);
            Integer queries = Limits.getQueries();
            Integer dml = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            Test.stopTest();

            Assert.isTrue(queries <= 3, 'getGroup should stay within 3 SOQL queries');
            Assert.areEqual(0, dml, 'getGroup should not write');
            Assert.isTrue(cpu <= 800, 'getGroup should stay within 800 ms of CPU');
            Assert.areEqual('Rivera Family', detail.details.name, 'The details should name the group');
            Assert.areEqual(3, detail.details.memberCount, 'The group should count 3 members');
            Assert.areEqual('Maria Rivera', detail.details.leaderName, 'Maria should lead the group');
            Assert.areEqual(5, detail.details.hoursThisYear, 'Hours should be the group\'s Hours This Year');
            Assert.areEqual(3, detail.members.size(), 'All three members should come back');
            Assert.areEqual('Leader', detail.members[0].role, 'Maria should be the Leader');
            Assert.areEqual('Maria Rivera', detail.members[0].name, 'The first member should be Maria');
            Assert.areEqual('Minor', detail.members[1].role, 'Leo should be a Minor');
            Assert.isTrue(detail.members[1].minor, 'Leo should be a minor');
            Assert.isTrue(detail.members[1].waiverCurrent, 'Leo has a current waiver');
            Assert.areEqual('Member', detail.members[2].role, 'Ana should be a Member');
            Assert.isFalse(detail.members[2].waiverCurrent, 'Ana has no waiver');
            Assert.areEqual(ana.Id, detail.members[2].contactId, 'The member should carry its Contact');
        }
    }

    @IsTest
    static void getGroupAnswersNotFoundForAGoneGroup() {
        System.runAs(coordinator()) {
            PW_Volunteer_Group__c oldTeam = groupNamed('Old Team', null);
            Database.delete(oldTeam);
            Assert.areEqual(NOT_FOUND, refusal('getGroup', oldTeam.Id, null), 'A deleted group should be Not Found');
            Assert.areEqual(NOT_FOUND, refusal('getGroup', null, null), 'No group Id should be Not Found');
        }
    }

    @IsTest
    static void getGroupAnswersNotFoundForAGroupTheUserCannotSee() {
        PW_Volunteer_Group__c hidden = groupNamed('Hidden Team', null);
        System.runAs(userWith(new List<String>{ 'PW_Chapter_Coordinator' })) {
            Assert.areEqual(
                NOT_FOUND,
                refusal('getGroup', hidden.Id, null),
                'A group the user cannot see should be Not Found'
            );
            Assert.isTrue(SERVICE.listGroups('Name', null).isEmpty(), 'A group the user cannot see is not listed');
        }
    }

    @IsTest
    static void aUserWithoutPortwoodAccessIsRefused() {
        PW_Volunteer_Group__c team = groupNamed('Acme Team', null);
        System.runAs(userWith(new List<String>())) {
            Assert.areEqual(NOT_AUTHORIZED, refusal('listGroups', 'Name', null), 'listGroups should be refused');
            Assert.areEqual(NOT_AUTHORIZED, refusal('getGroup', team.Id, null), 'getGroup should be refused');
        }
    }
}
