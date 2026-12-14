/**
 * Tests for the portal group rules of GRP-018 (red team RT-42 to RT-44): every new person needs a
 * birthdate, the role is Member or Minor, calls that make new people are limited per leader, a group
 * is never read whole, and staff picking a member as leader makes them the Leader member.
 *
 * Portal paths run as a user with no object access, with the identity PW_IdentityResolver would
 * resolve. Records come from PW_TestDataFactory.
 */
@IsTest(
    testFor='ApexClass:PW_GroupsGroupsPortalRules, ApexClass:PW_GroupsGroupsService, ApexClass:PW_GroupsGroupsSystem, ApexClass:PW_GroupsGroupsPlan, ApexClass:PW_GroupsGroupsRules, ApexClass:PW_GroupsGroupsViews'
)
private class PW_GroupsGroupsPortalRulesTest {
    private static final PW_GroupsGroupsService SERVICE = new PW_GroupsGroupsService();
    private static final String BIRTHDATE_NEEDED = 'PW_Error_Grp_Birthdate_Needed';

    private static User portalUser() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
    }

    private static PW_Identity sessionOf(Id contactId) {
        return new PW_Identity(contactId, PW_Identity.MODE_MAGIC_LINK, null);
    }

    private static Contact named(String firstName, String lastName) {
        return PW_TestDataFactory.contact()
            .withAge(40)
            .put('FirstName', firstName)
            .put('LastName', lastName)
            .insertMany(1)[0];
    }

    private static PW_Volunteer_Group__c crewLedBy(Id leaderId) {
        PW_Volunteer_Group__c crew = PW_TestDataFactoryPeople.volunteerGroup()
            .withLeader(leaderId)
            .put('Name', 'Harbor Crew')
            .put('PW_Group_Type__c', 'Company Team')
            .put('PW_Active__c', true)
            .insertMany(1)[0];
        enrol(crew.Id, leaderId, 'Leader');
        return crew;
    }

    private static PW_Group_Member__c enrol(Id groupId, Id contactId, String role) {
        return PW_TestDataFactoryPeople.groupMember()
            .withVolunteerGroup(groupId)
            .withContact(contactId)
            .put('PW_Member_Type__c', role)
            .insertMany(1)[0];
    }

    // Adds that many factory Contacts to a group as Members.
    private static List<PW_Group_Member__c> fill(Id groupId, Integer count) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Contact other : PW_TestDataFactory.createContacts(count)) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Group_Member__c.PW_Volunteer_Group__c => groupId,
                    PW_Group_Member__c.PW_Contact__c => other.Id,
                    PW_Group_Member__c.PW_Member_Type__c => 'Member'
                }
            );
        }
        return PW_TestDataFactoryPeople.groupMember().insertRows(rows);
    }

    private static PW_MemberInputDto person(String firstName, String role, Date birthdate) {
        PW_MemberInputDto input = new PW_MemberInputDto();
        input.firstName = firstName;
        input.lastName = 'Cole';
        input.role = role;
        input.birthdate = birthdate;
        return input;
    }

    private static PW_MemberInputDto byId(Id contactId, String role) {
        PW_MemberInputDto input = person('Known', role, null);
        input.contactId = contactId;
        return input;
    }

    private static String tryAdd(Id leaderId, List<PW_MemberInputDto> people) {
        try {
            SERVICE.addMyGroupMembers(sessionOf(leaderId), people);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    private static Date yearsAgo(Integer years) {
        return Date.today().addYears(-years);
    }

    private static Integer madeCount() {
        return [SELECT COUNT() FROM Contact WHERE LastName = 'Cole'];
    }

    @IsTest
    static void aNewPersonNeedsABirthdateAndNobodyIsAddedAsLeader() {
        Contact maria = named('Maria', 'Rivera');
        crewLedBy(maria.Id);
        Map<String, String> answers = new Map<String, String>();
        System.runAs(portalUser()) {
            answers.put(
                'no birthdate',
                tryAdd(maria.Id, new List<PW_MemberInputDto>{ person('Sofia', 'Member', null) })
            );
            answers.put(
                'leader',
                tryAdd(maria.Id, new List<PW_MemberInputDto>{ person('Ben', 'Leader', yearsAgo(30)) })
            );
        }
        Assert.areEqual(BIRTHDATE_NEEDED, answers.get('no birthdate'), 'A new person needs a birthdate');
        Assert.areEqual(PW_Exception.LABEL_VALIDATION, answers.get('leader'), 'Only staff name a leader');
        Assert.areEqual(0, madeCount(), 'No Contact is made');
    }

    @IsTest
    static void anExistingWardWithNoBirthdateIsAddedAsAMinor() {
        Contact maria = named('Maria', 'Rivera');
        PW_Volunteer_Group__c crew = crewLedBy(maria.Id);
        Contact leo = PW_TestDataFactory.contact()
            .put('FirstName', 'Leo')
            .put('LastName', 'Rivera')
            .put('Birthdate', null)
            .put('PW_Guardian__c', maria.Id)
            .insertMany(1)[0];
        String answer;
        System.runAs(portalUser()) {
            answer = tryAdd(maria.Id, new List<PW_MemberInputDto>{ byId(leo.Id, 'Member') });
        }
        Assert.isNull(answer, 'Leo is added');
        Assert.areEqual(
            'Minor',
            [
                SELECT PW_Member_Type__c
                FROM PW_Group_Member__c
                WHERE PW_Contact__c = :leo.Id AND PW_Volunteer_Group__c = :crew.Id
            ]
            .PW_Member_Type__c,
            'A ward with no birthdate counts as a minor'
        );
    }

    @IsTest
    static void theEleventhCallThatMakesPeopleWaitsButExistingPeopleStillJoin() {
        Account household = PW_TestDataFactory.createAccounts(1)[0];
        Contact pat = PW_TestDataFactory.contact()
            .withAge(45)
            .put('FirstName', 'Pat')
            .put('LastName', 'Morgan')
            .put('AccountId', household.Id)
            .put('PW_Manages_Household__c', true)
            .insertMany(1)[0];
        Contact kim = PW_TestDataFactory.contact()
            .withAge(44)
            .put('FirstName', 'Kim')
            .put('LastName', 'Morgan')
            .put('AccountId', household.Id)
            .insertMany(1)[0];
        crewLedBy(pat.Id);
        for (Integer i = 0; i < 9; i++) {
            PW_RateLimiter.check(PW_GroupsGroupsPortalRules.NEW_PEOPLE_RATE_KEY + pat.Id, 10, 86400);
        }
        List<String> answers = new List<String>();
        System.runAs(portalUser()) {
            Test.startTest();
            answers.add(tryAdd(pat.Id, new List<PW_MemberInputDto>{ person('Nobirth', 'Member', null) }));
            answers.add(tryAdd(pat.Id, new List<PW_MemberInputDto>{ person('Tenth', 'Member', yearsAgo(30)) }));
            answers.add(tryAdd(pat.Id, new List<PW_MemberInputDto>{ person('Eleventh', 'Member', yearsAgo(30)) }));
            answers.add(tryAdd(pat.Id, new List<PW_MemberInputDto>{ byId(kim.Id, 'Member') }));
            Test.stopTest();
        }
        Assert.areEqual(BIRTHDATE_NEEDED, answers[0], 'A refused call does not count');
        Assert.isNull(answers[1], 'The 10th call that makes people works');
        Assert.areEqual(PW_Exception.LABEL_RATE_LIMITED, answers[2], 'The 11th waits');
        Assert.isNull(answers[3], 'Adding Kim by her Id still works');
        Assert.areEqual(1, madeCount(), 'Only the 10th call made someone');
    }

    @IsTest
    static void aGroupOf250AnswersItsFirst200AndCountsThemAll() {
        Contact pat = named('Pat', 'Morgan');
        PW_Volunteer_Group__c crew = crewLedBy(pat.Id);
        fill(crew.Id, 249);
        update new PW_Volunteer_Group__c(Id = crew.Id, PW_Hours_This_Year__c = 1234.5);
        PW_MyGroupDto mine;
        Integer queries;
        System.runAs(portalUser()) {
            Test.startTest();
            mine = SERVICE.getMyGroup(sessionOf(pat.Id));
            queries = Limits.getQueries();
            Test.stopTest();
        }
        Assert.areEqual(200, mine.members.size(), 'The answer lists 200 members');
        Assert.areEqual(250, mine.details.memberCount, 'memberCount counts them all');
        Assert.areEqual(1234.5, mine.details.hoursThisYear, 'Hours this year is the group\'s own nightly total (A52)');
        Assert.areEqual(pat.Id, mine.members[0].contactId, 'Pat comes first');
        for (Integer i = 2; i < mine.members.size(); i++) {
            Assert.isTrue(mine.members[i - 1].name <= mine.members[i].name, 'Then by name');
        }
        Assert.isTrue(queries <= 4, 'getMyGroup stays within 4 SOQL queries: ' + queries);
    }

    @IsTest
    static void removeAndAddStayWithinTheirBudgetsInABigGroup() {
        Contact pat = named('Pat', 'Morgan');
        PW_Volunteer_Group__c crew = crewLedBy(pat.Id);
        List<PW_Group_Member__c> members = fill(crew.Id, 220);
        PW_MyGroupDto afterRemove;
        Integer removeQueries;
        Integer removeDml;
        System.runAs(portalUser()) {
            Test.startTest();
            afterRemove = SERVICE.removeMyGroupMember(sessionOf(pat.Id), members[0].Id);
            removeQueries = Limits.getQueries();
            removeDml = Limits.getDmlStatements();
            Test.stopTest();
        }
        Assert.isTrue(removeQueries <= 4, 'removeMyGroupMember stays within 4 SOQL: ' + removeQueries);
        Assert.isTrue(removeDml <= 1, 'removeMyGroupMember stays within 1 DML: ' + removeDml);
        Assert.areEqual(220, afterRemove.details.memberCount, 'Pat and 219 others are left');
        Assert.areEqual(200, afterRemove.members.size(), 'The answer lists 200');
    }

    @IsTest
    static void addingToABigGroupReadsOnlyTheNamedMembers() {
        Contact pat = named('Pat', 'Morgan');
        PW_Volunteer_Group__c crew = crewLedBy(pat.Id);
        fill(crew.Id, 220);
        String answer;
        Integer queries;
        Integer dml;
        System.runAs(portalUser()) {
            Test.startTest();
            answer = tryAdd(pat.Id, new List<PW_MemberInputDto>{ person('Ben', 'Member', yearsAgo(30)) });
            queries = Limits.getQueries();
            dml = Limits.getDmlStatements();
            Test.stopTest();
        }
        Assert.isNull(answer, 'Ben is added');
        Assert.isTrue(queries <= 12, 'addMyGroupMembers stays within 12 SOQL: ' + queries);
        Assert.isTrue(dml <= 7, 'addMyGroupMembers stays within 7 DML: ' + dml);
        Assert.areEqual(
            222,
            [SELECT COUNT() FROM PW_Group_Member__c WHERE PW_Volunteer_Group__c = :crew.Id],
            'Ben joins'
        );
    }

    @IsTest
    static void staffStillAddAnAdultWithNoBirthdate() {
        System.runAs(PW_TestDataFactory.createUser(
            'Minimum Access - Salesforce',
            new List<String>{ 'PW_Coordinator' }
        )) {
            Contact pat = named('Pat', 'Morgan');
            PW_Volunteer_Group__c crew = crewLedBy(pat.Id);
            List<PW_GroupMemberViewDto> views = SERVICE.addMembers(
                crew.Id,
                new List<PW_MemberInputDto>{ person('Ben', 'Member', null) }
            );
            Assert.areEqual(1, views.size(), 'Ben is added by staff');
        }
    }

    @IsTest
    static void pickingAMemberAsLeaderMakesThemTheLeaderMember() {
        System.runAs(PW_TestDataFactory.createUser(
            'Minimum Access - Salesforce',
            new List<String>{ 'PW_Coordinator' }
        )) {
            Contact maria = named('Maria', 'Rivera');
            Contact carlos = named('Carlos', 'Rivera');
            PW_Volunteer_Group__c family = crewLedBy(maria.Id);
            enrol(family.Id, carlos.Id, 'Member');
            PW_GroupDraftDto draft = new PW_GroupDraftDto();
            draft.groupId = family.Id;
            draft.name = 'Rivera Family';
            draft.kind = 'Family';
            draft.leaderContactId = carlos.Id;
            Test.startTest();
            SERVICE.saveGroup(draft);
            Integer queries = Limits.getQueries();
            Integer dml = Limits.getDmlStatements();
            Test.stopTest();
            Map<Id, String> roleOf = new Map<Id, String>();
            for (PW_Group_Member__c member : [
                SELECT PW_Contact__c, PW_Member_Type__c
                FROM PW_Group_Member__c
                WHERE PW_Volunteer_Group__c = :family.Id
            ]) {
                roleOf.put(member.PW_Contact__c, member.PW_Member_Type__c);
            }
            Assert.areEqual(2, roleOf.size(), 'Still 2 Group Members');
            Assert.areEqual('Leader', roleOf.get(carlos.Id), 'Carlos is the Leader member');
            Assert.areEqual('Member', roleOf.get(maria.Id), 'Maria is a Member');
            Assert.isTrue(queries <= 3, 'saveGroup stays within 3 SOQL: ' + queries);
            Assert.isTrue(dml <= 2, 'saveGroup stays within 2 DML: ' + dml);
        }
    }
}
