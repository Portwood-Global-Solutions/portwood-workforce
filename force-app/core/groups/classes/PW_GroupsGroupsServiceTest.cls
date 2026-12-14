@IsTest(
    testFor='ApexClass:PW_GroupsGroupsService, ApexClass:PW_GroupsGroupsRules, ApexClass:PW_GroupsGroupsPlan, ApexClass:PW_GroupsGroupsViews'
)
private class PW_GroupsGroupsServiceTest {
    private static final String NOT_LEADER = 'PW_Error_Grp_Not_Leader';
    private static final String NEEDS_GUARDIAN = 'PW_Error_Grp_Minor_Needs_Guardian';
    private static final String TOO_YOUNG = 'PW_Error_Grp_Too_Young';
    private static final String VALIDATION = PW_Exception.LABEL_VALIDATION;
    private static final String NOT_AUTHORIZED = PW_Exception.LABEL_NOT_AUTHORIZED;
    private static final String NOT_FOUND = 'PW_Error_Not_Found';

    private static final PW_GroupsGroupsService SERVICE = new PW_GroupsGroupsService();

    // A coordinator user, or with no access names a user with no object access, like a portal request.
    private static User userWith(List<String> accessNames) {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', accessNames);
    }

    private static Contact person(String firstName, String lastName) {
        return PW_TestDataFactory.contact().put('FirstName', firstName).put('LastName', lastName).insertMany(1)[0];
    }

    private static Contact minorOf(String firstName, Integer years, Id guardianId) {
        return PW_TestDataFactory.contact()
            .withAge(years)
            .put('FirstName', firstName)
            .put('LastName', 'Rivera')
            .put('PW_Guardian__c', guardianId)
            .insertMany(1)[0];
    }

    private static PW_Volunteer_Group__c groupLedBy(String name, String kind, Id leaderId) {
        return PW_TestDataFactoryPeople.volunteerGroup()
            .withLeader(leaderId)
            .put('Name', name)
            .put('PW_Group_Type__c', kind)
            .insertMany(1)[0];
    }

    private static PW_Group_Member__c member(Id groupId, Id contactId, String role) {
        return PW_TestDataFactoryPeople.groupMember()
            .withVolunteerGroup(groupId)
            .withContact(contactId)
            .put('PW_Member_Type__c', role)
            .insertMany(1)[0];
    }

    private static PW_Volunteer_Group__c ledGroup(String name, String kind, Id leaderId) {
        PW_Volunteer_Group__c record = groupLedBy(name, kind, leaderId);
        member(record.Id, leaderId, 'Leader');
        return record;
    }

    private static PW_Identity signedIn(Id contactId) {
        return new PW_Identity(contactId, PW_Identity.MODE_MAGIC_LINK, null);
    }

    private static PW_MemberInputDto newPerson(String firstName, String lastName, String role) {
        PW_MemberInputDto input = new PW_MemberInputDto();
        input.firstName = firstName;
        input.lastName = lastName;
        input.role = role;
        return input;
    }

    private static PW_MemberInputDto existing(Id contactId, String role) {
        PW_MemberInputDto input = new PW_MemberInputDto();
        input.contactId = contactId;
        input.role = role;
        return input;
    }

    private static PW_GroupDraftDto draft(String name, String kind, Id leaderId) {
        PW_GroupDraftDto draft = new PW_GroupDraftDto();
        draft.name = name;
        draft.kind = kind;
        draft.leaderContactId = leaderId;
        return draft;
    }

    private static Id fakeId(Schema.SObjectType objectType) {
        return objectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000009';
    }

    private static Integer membersOf(Id groupId) {
        return [SELECT COUNT() FROM PW_Group_Member__c WHERE PW_Volunteer_Group__c = :groupId];
    }

    // Runs one operation and answers the label key it was refused with, or null when it worked.
    private static String refusal(String operation, Object first, Object second) {
        PW_GroupsGroupsService groups = SERVICE;
        try {
            switch on operation {
                when 'saveGroup' {
                    groups.saveGroup((PW_GroupDraftDto) first);
                }
                when 'addMembers' {
                    groups.addMembers((Id) first, (List<PW_MemberInputDto>) second);
                }
                when 'getMyGroup' {
                    groups.getMyGroup((PW_Identity) first);
                }
                when 'addMyGroupMembers' {
                    groups.addMyGroupMembers((PW_Identity) first, (List<PW_MemberInputDto>) second);
                }
                when else {
                    groups.removeMyGroupMember((PW_Identity) first, (Id) second);
                }
            }
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    @IsTest
    static void saveGroupMakesTheGroupWithItsLeader() {
        System.runAs(userWith(new List<String>{ 'PW_Coordinator' })) {
            Contact maria = person('Maria', 'Rivera');
            Test.startTest();
            PW_GroupViewDto view = SERVICE.saveGroup(draft('Rivera Family', 'Family', maria.Id));
            Assert.isTrue(Limits.getQueries() <= 3, 'saveGroup should stay within 3 SOQL queries');
            Assert.isTrue(Limits.getDmlStatements() <= 2, 'saveGroup should stay within 2 DML statements');
            Test.stopTest();

            PW_Volunteer_Group__c saved = [
                SELECT PW_Group_Type__c, PW_Leader__c, PW_Active__c
                FROM PW_Volunteer_Group__c
                WHERE Id = :view.groupId
            ];
            Assert.areEqual('Family', saved.PW_Group_Type__c, 'The group type should be saved');
            Assert.areEqual(maria.Id, saved.PW_Leader__c, 'Maria should lead the group');
            Assert.isTrue(saved.PW_Active__c, 'A new group should be Active');
            PW_Group_Member__c leader = [
                SELECT PW_Member_Type__c, PW_Joined_On__c
                FROM PW_Group_Member__c
                WHERE PW_Volunteer_Group__c = :view.groupId
            ];
            Assert.areEqual('Leader', leader.PW_Member_Type__c, 'Maria should be the Leader member');
            Assert.areEqual(Date.today(), leader.PW_Joined_On__c, 'Maria should join today');
            Assert.areEqual('Rivera Family', view.name, 'The answer should carry the name');
            Assert.areEqual('Maria Rivera', view.leaderName, 'The answer should carry the leader name');
            Assert.areEqual(1, view.memberCount, 'The group should count its leader');
        }
    }

    @IsTest
    static void saveGroupWithANewLeaderAddsThemAsLeader() {
        System.runAs(userWith(new List<String>{ 'PW_Coordinator' })) {
            Contact pat = person('Pat', 'Morgan');
            Contact ana = person('Ana', 'Ruiz');
            PW_Volunteer_Group__c team = ledGroup('Acme Team', 'Company Team', pat.Id);
            PW_GroupDraftDto change = draft('Acme Logistics Team', 'Company Team', ana.Id);
            change.groupId = team.Id;

            PW_GroupViewDto view = SERVICE.saveGroup(change);

            Assert.areEqual('Acme Logistics Team', view.name, 'The name should change');
            Assert.areEqual(2, view.memberCount, 'Ana should join as a second member');
            Assert.areEqual('Ana Ruiz', view.leaderName, 'Ana should lead the group');

            // A22: a group saved with no leader has no members, then a later save names its leader.
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            PW_GroupViewDto club = SERVICE.saveGroup(draft('Book Club', 'Community Group', null));
            Assert.isTrue(Limits.getQueries() - queries <= 3, 'saveGroup should stay within 3 SOQL queries');
            Assert.isTrue(Limits.getDmlStatements() - statements <= 2, 'saveGroup should stay within 2 DML');
            Assert.isTrue(Limits.getCpuTime() - cpu <= 500, 'saveGroup should stay within 500 ms of CPU');
            Assert.isNull(
                [SELECT PW_Leader__c FROM PW_Volunteer_Group__c WHERE Id = :club.groupId].PW_Leader__c,
                'The group should have no leader'
            );
            Assert.areEqual(0, membersOf(club.groupId), 'A group with no leader should have no members');
            Assert.isTrue(String.isBlank(club.leaderName), 'The answer should have a blank leader name');
            Assert.areEqual(0, club.memberCount, 'The group should have no members');

            // 200 more calls of 1 query each pass one transaction's 100 queries, so four jobs of 50 run in
            // their own transactions. A call over budget fails its job, which rolls its groups back.
            Test.startTest();
            System.enqueueJob(new LeaderlessSaves());
            System.enqueueJob(new LeaderlessSaves());
            System.enqueueJob(new LeaderlessSaves());
            System.enqueueJob(new LeaderlessSaves());
            Test.stopTest();

            PW_GroupDraftDto named = draft('Book Club', 'Community Group', pat.Id);
            named.groupId = club.groupId;
            PW_GroupViewDto after = SERVICE.saveGroup(named);
            PW_Group_Member__c leader = [
                SELECT PW_Contact__c, PW_Member_Type__c
                FROM PW_Group_Member__c
                WHERE PW_Volunteer_Group__c = :club.groupId
            ];
            Assert.areEqual(pat.Id, leader.PW_Contact__c, 'Pat should join the group');
            Assert.areEqual('Leader', leader.PW_Member_Type__c, 'Pat should be the Leader member');
            Assert.areEqual('Pat Morgan', after.leaderName, 'The answer should carry the leader name');
            Assert.areEqual(1, after.memberCount, 'The group should count its leader');
        }
        Assert.areEqual(
            200,
            [SELECT COUNT() FROM PW_Volunteer_Group__c WHERE PW_Leader__c = NULL AND Name LIKE 'Book Club %'],
            'Every call should save its group within the saveGroup budget'
        );
    }

    /**
     * Saves 50 leaderless groups in its own transaction, one saveGroup call each, and fails when a call
     * passes the saveGroup budget (3 SOQL, 2 DML, 500 ms CPU) or saves a member.
     */
    private class LeaderlessSaves implements Queueable, Finalizer {
        /**
         * Saves the job's 50 groups and checks each call's budget.
         * @param context the job
         */
        public void execute(QueueableContext context) {
            System.attachFinalizer(new LeaderlessSaves());
            for (Integer i = 0; i < 50; i++) {
                Integer queries = Limits.getQueries();
                Integer statements = Limits.getDmlStatements();
                Integer cpu = Limits.getCpuTime();
                PW_GroupViewDto view = SERVICE.saveGroup(draft('Book Club ' + i, 'Community Group', null));
                Assert.isTrue(Limits.getQueries() - queries <= 3, 'saveGroup should stay within 3 SOQL queries');
                Assert.isTrue(Limits.getDmlStatements() - statements <= 2, 'saveGroup should stay within 2 DML');
                Assert.isTrue(Limits.getCpuTime() - cpu <= 500, 'saveGroup should stay within 500 ms of CPU');
                Assert.areEqual(0, view.memberCount, 'A group with no leader should have no members');
            }
        }

        /**
         * Checks that the job finished.
         * @param context the finished job
         */
        public void execute(FinalizerContext context) {
            Assert.areEqual(ParentJobResult.SUCCESS, context.getResult(), 'The job should save all 50 groups');
        }
    }

    @IsTest
    static void saveGroupRefusesABadDraft() {
        System.runAs(userWith(new List<String>{ 'PW_Coordinator' })) {
            Contact maria = person('Maria', 'Rivera');
            PW_GroupDraftDto unseen = draft('Rivera Family', 'Family', maria.Id);
            unseen.groupId = fakeId(PW_Volunteer_Group__c.SObjectType);
            Assert.areEqual(VALIDATION, refusal('saveGroup', null, null), 'A missing draft should be refused');
            Assert.areEqual(
                VALIDATION,
                refusal('saveGroup', draft(' ', 'Family', maria.Id), null),
                'A blank name should be refused'
            );
            Assert.areEqual(
                VALIDATION,
                refusal('saveGroup', draft('Rivera Family', 'Club', maria.Id), null),
                'An unknown kind should be refused'
            );
            Assert.areEqual(
                VALIDATION,
                refusal('saveGroup', draft('Rivera Family', 'Family', fakeId(Account.SObjectType)), null),
                'A leader that is not a Contact Id should be refused'
            );
            Assert.areEqual(
                NOT_FOUND,
                refusal('saveGroup', unseen, null),
                'A group the user cannot see should be not found'
            );
            Assert.areEqual(
                NOT_FOUND,
                refusal('saveGroup', draft('Rivera Family', 'Family', fakeId(Contact.SObjectType)), null),
                'A leader the user cannot see should be not found'
            );
            Assert.areEqual(0, [SELECT COUNT() FROM PW_Volunteer_Group__c], 'No group should be made');
        }
    }

    @IsTest
    static void saveGroupRunsInUserMode() {
        Contact maria = person('Maria', 'Rivera');
        PW_TestDataFactoryPeople.volunteerGroup().withLeader(maria.Id).put('Name', 'Chen Family').insertMany(1);
        Boolean refused = false;
        System.runAs(userWith(new List<String>())) {
            try {
                SERVICE.saveGroup(draft('Oak Street Neighbors', 'Community Group', maria.Id));
            } catch (Exception error) {
                refused = true;
            }
        }
        Assert.isTrue(refused, 'A user with no Portwood access should not save a group');
        Assert.areEqual(
            0,
            [SELECT COUNT() FROM PW_Volunteer_Group__c WHERE Name = 'Oak Street Neighbors'],
            'No group should be made'
        );
    }

    @IsTest
    static void addMembersAddsKnownAndNewPeople() {
        System.runAs(userWith(new List<String>{ 'PW_Coordinator' })) {
            Contact pat = person('Pat', 'Morgan');
            Contact ana = person('Ana', 'Ruiz');
            PW_Volunteer_Group__c team = ledGroup('Acme Logistics Team', 'Company Team', pat.Id);
            PW_MemberInputDto ben = newPerson('Ben', 'Cole', 'Member');
            ben.email = 'ben.cole@example.org';

            Test.startTest();
            List<PW_GroupMemberViewDto> views = SERVICE
                .addMembers(team.Id, new List<PW_MemberInputDto>{ existing(ana.Id, 'Member'), ben });
            Assert.isTrue(Limits.getQueries() <= 8, 'addMembers should stay within 8 SOQL queries');
            Assert.isTrue(Limits.getDmlStatements() <= 4, 'addMembers should stay within 4 DML statements');
            Test.stopTest();

            Assert.areEqual(2, views.size(), 'The answer should list both people');
            Assert.isFalse(views[0].minor, 'Ana is an adult');
            Assert.isFalse(views[1].minor, 'Ben is an adult');
            Assert.areEqual('Ben Cole', views[1].name, 'Ben should be named');
            Assert.areEqual(
                'ben.cole@example.org',
                [SELECT Email FROM Contact WHERE Id = :views[1].contactId].Email,
                'Ben should be a new Contact'
            );
            Assert.areEqual(1, [SELECT COUNT() FROM Contact WHERE LastName = 'Ruiz'], 'No second Ana should be made');
            Assert.areEqual(3, membersOf(team.Id), 'Ana and Ben should join Pat');
        }
    }

    @IsTest
    static void addMembersDoesNotAddSomeoneTwice() {
        System.runAs(userWith(new List<String>{ 'PW_Coordinator' })) {
            Contact pat = person('Pat', 'Morgan');
            PW_Volunteer_Group__c team = ledGroup('Acme Logistics Team', 'Company Team', pat.Id);

            List<PW_GroupMemberViewDto> views = SERVICE
                .addMembers(
                    team.Id,
                    new List<PW_MemberInputDto>{ existing(pat.Id, 'Member'), existing(pat.Id, 'Member') }
                );

            Assert.areEqual(1, views.size(), 'A repeated person should be listed once');
            Assert.areEqual('Leader', views[0].role, 'Pat should stay the leader');
            Assert.areEqual(1, membersOf(team.Id), 'Pat should not be added twice');
        }
    }

    @IsTest
    static void addMembersNeedsAMinorsGuardianInTheGroup() {
        PW_GroupsGroupsRules.guardianAgeOverride = 18;
        System.runAs(userWith(new List<String>{ 'PW_Coordinator' })) {
            Contact rosa = person('Rosa', 'Diaz');
            Contact maria = person('Maria', 'Rivera');
            Contact leo = minorOf('Leo', 15, maria.Id);
            PW_Volunteer_Group__c club = ledGroup('Northside High Key Club', 'School', rosa.Id);
            PW_MemberInputDto newKid = newPerson('Lily', 'Diaz', 'Minor');
            newKid.birthdate = Date.today().addYears(-15);

            Assert.areEqual(
                NEEDS_GUARDIAN,
                refusal('addMembers', club.Id, new List<PW_MemberInputDto>{ existing(leo.Id, 'Minor') }),
                'Leo needs his guardian in the group'
            );
            Assert.areEqual(
                NEEDS_GUARDIAN,
                refusal('addMembers', club.Id, new List<PW_MemberInputDto>{ newKid }),
                'A new minor has no guardian yet'
            );
            Assert.areEqual(1, membersOf(club.Id), 'Nobody should join');

            List<PW_GroupMemberViewDto> views = SERVICE
                .addMembers(
                    club.Id,
                    new List<PW_MemberInputDto>{ existing(leo.Id, 'Member'), existing(maria.Id, 'Member') }
                );
            Assert.areEqual('Minor', views[0].role, 'Leo joins as a Minor when his guardian joins too');
            Assert.isTrue(views[0].minor, 'Leo is a minor');
        }
    }

    @IsTest
    static void addMembersTakes100PeopleInOneCall() {
        System.runAs(userWith(new List<String>{ 'PW_Coordinator' })) {
            Contact leader = person('Harbor', 'Lead');
            PW_Volunteer_Group__c crew = ledGroup('Harbor Credit Union Crew', 'Company Team', leader.Id);
            List<PW_MemberInputDto> inputs = new List<PW_MemberInputDto>();
            for (Contact adult : PW_TestDataFactory.contact().withAge(30).insertMany(100)) {
                inputs.add(existing(adult.Id, 'Member'));
            }

            Test.startTest();
            List<PW_GroupMemberViewDto> views = SERVICE.addMembers(crew.Id, inputs);
            Assert.isTrue(Limits.getQueries() <= 8, 'addMembers should stay within 8 SOQL queries');
            Assert.isTrue(Limits.getDmlStatements() <= 4, 'addMembers should stay within 4 DML statements');
            Assert.isTrue(Limits.getCpuTime() <= 1500, 'addMembers should stay within 1500 ms of CPU');
            Test.stopTest();

            Assert.areEqual(100, views.size(), 'The answer should list 100 members');
            Assert.areEqual(101, membersOf(crew.Id), 'The group should count its leader too');
        }
    }

    @IsTest
    static void addMembersRefusesBadInput() {
        System.runAs(userWith(new List<String>{ 'PW_Coordinator' })) {
            Contact pat = person('Pat', 'Morgan');
            PW_Volunteer_Group__c team = groupLedBy('Acme Team', 'Company Team', pat.Id);
            PW_MemberInputDto badEmail = newPerson('Ben', 'Cole', 'Member');
            badEmail.email = 'ben at acme';
            PW_MemberInputDto future = newPerson('Ben', 'Cole', 'Member');
            future.birthdate = Date.today().addDays(1);
            List<PW_MemberInputDto> tooMany = new List<PW_MemberInputDto>();
            for (Integer i = 0; i < 101; i++) {
                tooMany.add(newPerson('P', 'Person ' + i, 'Member'));
            }
            List<List<PW_MemberInputDto>> cases = new List<List<PW_MemberInputDto>>{
                null,
                new List<PW_MemberInputDto>(),
                tooMany,
                new List<PW_MemberInputDto>{ newPerson('Ben', 'Cole', 'Boss') },
                new List<PW_MemberInputDto>{ newPerson('Ben', '', 'Member') },
                new List<PW_MemberInputDto>{ badEmail },
                new List<PW_MemberInputDto>{ future },
                new List<PW_MemberInputDto>{ newPerson('Leo', 'Rivera', 'Minor') },
                new List<PW_MemberInputDto>{ existing(team.Id, 'Member') }
            };
            for (List<PW_MemberInputDto> members : cases) {
                Assert.areEqual(
                    VALIDATION,
                    refusal('addMembers', team.Id, members),
                    'Bad input should be refused: ' + members
                );
            }
            Assert.areEqual(
                VALIDATION,
                refusal('addMembers', null, new List<PW_MemberInputDto>{ newPerson('Ben', 'Cole', 'Member') }),
                'A group is required'
            );
            Assert.areEqual(
                NOT_FOUND,
                refusal(
                    'addMembers',
                    team.Id,
                    new List<PW_MemberInputDto>{ existing(fakeId(Contact.SObjectType), 'Member') }
                ),
                'A Contact the user cannot see should be not found'
            );
            Assert.areEqual(
                NOT_FOUND,
                refusal(
                    'addMembers',
                    fakeId(PW_Volunteer_Group__c.SObjectType),
                    new List<PW_MemberInputDto>{ newPerson('Ben', 'Cole', 'Member') }
                ),
                'A group the user cannot see should be not found'
            );
            Assert.areEqual(0, membersOf(team.Id), 'Nobody should join');
        }
    }

    @IsTest
    static void getMyGroupListsTheLeadersGroupOnly() {
        PW_GroupsGroupsRules.guardianAgeOverride = 18;
        Contact maria = person('Maria', 'Rivera');
        Contact carlos = person('Carlos', 'Rivera');
        Contact leo = minorOf('Leo', 15, maria.Id);
        PW_Volunteer_Group__c family = ledGroup('Rivera Family', 'Family', maria.Id);
        member(family.Id, carlos.Id, 'Member');
        member(family.Id, leo.Id, 'Minor');
        PW_TestDataFactoryCompliance.waiverAcceptance()
            .withContact(carlos.Id)
            .withStatus('Valid')
            .withExpiresOn(Date.today().addDays(30))
            .insertMany(1);
        Contact wei = person('Wei', 'Chen');
        ledGroup('Chen Family', 'Family', wei.Id);

        System.runAs(userWith(new List<String>())) {
            Test.startTest();
            PW_MyGroupDto mine = SERVICE.getMyGroup(signedIn(maria.Id));
            Assert.isTrue(Limits.getQueries() <= 4, 'getMyGroup should stay within 4 SOQL queries');
            Assert.areEqual(0, Limits.getDmlStatements(), 'getMyGroup should not write');
            Test.stopTest();

            Assert.areEqual('Rivera Family', mine.details.name, 'The answer should be Maria\'s group');
            Assert.areEqual('Maria Rivera', mine.details.leaderName, 'Maria leads it');
            Assert.areEqual(3, mine.details.memberCount, 'The group has three members');
            Map<Id, PW_GroupMemberViewDto> byContact = new Map<Id, PW_GroupMemberViewDto>();
            for (PW_GroupMemberViewDto view : mine.members) {
                byContact.put(view.contactId, view);
            }
            Assert.isFalse(byContact.containsKey(wei.Id), 'No member of another group should be listed');
            Assert.isTrue(byContact.get(leo.Id).minor, 'Leo is a minor');
            Assert.areEqual('Minor', byContact.get(leo.Id).role, 'Leo is a Minor member');
            Assert.isFalse(byContact.get(leo.Id).waiverCurrent, 'Leo has no current waiver');
            Assert.isTrue(byContact.get(carlos.Id).waiverCurrent, 'Carlos has a current waiver');
        }
    }

    @IsTest
    static void portalOperationsNeedTheSignedInLeader() {
        Contact maria = person('Maria', 'Rivera');
        Contact carlos = person('Carlos', 'Rivera');
        PW_Volunteer_Group__c family = ledGroup('Rivera Family', 'Family', maria.Id);
        PW_Group_Member__c carlosMember = member(family.Id, carlos.Id, 'Member');
        PW_Identity kiosk = new PW_Identity(maria.Id, PW_Identity.MODE_KIOSK, null);
        List<PW_MemberInputDto> adult = new List<PW_MemberInputDto>{ newPerson('Ana', 'Ruiz', 'Member') };
        System.runAs(userWith(new List<String>())) {
            Assert.areEqual(
                NOT_LEADER,
                refusal('getMyGroup', signedIn(carlos.Id), null),
                'Only the leader should open the group'
            );
            for (PW_Identity identity : new List<PW_Identity>{ null, kiosk }) {
                Assert.areEqual(
                    NOT_AUTHORIZED,
                    refusal('getMyGroup', identity, null),
                    'getMyGroup needs a signed-in volunteer'
                );
                Assert.areEqual(
                    NOT_AUTHORIZED,
                    refusal('addMyGroupMembers', identity, adult),
                    'addMyGroupMembers needs a signed-in volunteer'
                );
                Assert.areEqual(
                    NOT_AUTHORIZED,
                    refusal('removeMyGroupMember', identity, carlosMember.Id),
                    'removeMyGroupMember needs a signed-in volunteer'
                );
            }
        }
        Assert.areEqual(2, membersOf(family.Id), 'Nothing should change');
    }

    @IsTest
    static void addMyGroupMembersAddsAMinorWithTheLeaderAsGuardian() {
        PW_GroupsGroupsRules.guardianAgeOverride = 18;
        Account household = PW_TestDataFactory.account().insertMany(1)[0];
        Contact maria = PW_TestDataFactory.contact()
            .put('FirstName', 'Maria')
            .put('LastName', 'Rivera')
            .put('AccountId', household.Id)
            .put('PW_Manages_Household__c', true)
            .insertMany(1)[0];
        ledGroup('Rivera Family', 'Family', maria.Id);
        PW_MemberInputDto leo = newPerson('Leo', 'Rivera', 'Minor');
        leo.birthdate = Date.today().addYears(-15);
        List<PW_GroupMemberViewDto> views;

        System.runAs(userWith(new List<String>())) {
            Test.startTest();
            views = SERVICE.addMyGroupMembers(signedIn(maria.Id), new List<PW_MemberInputDto>{ leo });
            Assert.isTrue(Limits.getQueries() <= 5, 'addMyGroupMembers should stay within 5 SOQL queries');
            Assert.isTrue(Limits.getDmlStatements() <= 3, 'addMyGroupMembers should stay within 3 DML statements');
            Test.stopTest();
        }
        Assert.areEqual(1, views.size(), 'Leo should be listed');
        Assert.areEqual('Minor', views[0].role, 'Leo is a Minor member');
        Assert.isTrue(views[0].minor, 'Leo is a minor');
        Assert.isFalse(views[0].waiverCurrent, 'Leo has no waiver yet');
        Contact saved = [SELECT PW_Guardian__c, PW_Is_Minor__c, AccountId FROM Contact WHERE Id = :views[0].contactId];
        Assert.areEqual(maria.Id, saved.PW_Guardian__c, 'Maria should be Leo\'s guardian');
        Assert.isTrue(saved.PW_Is_Minor__c, 'Leo should be a minor');
        Assert.areEqual(household.Id, saved.AccountId, 'Leo should join Maria\'s household');
    }

    @IsTest
    static void addMyGroupMembersRefusesAChildUnder13AndPeopleOutsideTheirScope() {
        Contact maria = person('Maria', 'Rivera');
        Contact ana = person('Ana', 'Ruiz');
        PW_Volunteer_Group__c family = ledGroup('Rivera Family', 'Family', maria.Id);
        PW_MemberInputDto sofia = newPerson('Sofia', 'Rivera', 'Member');
        sofia.birthdate = Date.today().addYears(-10);
        sofia.email = 'sofia@example.org';
        System.runAs(userWith(new List<String>())) {
            Assert.areEqual(
                TOO_YOUNG,
                refusal('addMyGroupMembers', signedIn(maria.Id), new List<PW_MemberInputDto>{ sofia }),
                'A child under 13 cannot be a member'
            );
            Assert.areEqual(
                NOT_FOUND,
                refusal(
                    'addMyGroupMembers',
                    signedIn(maria.Id),
                    new List<PW_MemberInputDto>{ existing(ana.Id, 'Member') }
                ),
                'Ana is outside Maria\'s scope'
            );
        }
        Assert.areEqual(0, [SELECT COUNT() FROM Contact WHERE FirstName = 'Sofia'], 'No Contact should be made');
        Assert.areEqual(1, membersOf(family.Id), 'No Group Member should be made');
    }

    @IsTest
    static void addMyGroupMembersAddsSomeoneTheLeaderIsGuardianFor() {
        Contact maria = person('Maria', 'Rivera');
        Contact leo = minorOf('Leo', 16, maria.Id);
        PW_Volunteer_Group__c family = ledGroup('Rivera Family', 'Family', maria.Id);
        List<PW_GroupMemberViewDto> views;
        System.runAs(userWith(new List<String>())) {
            views = SERVICE
                .addMyGroupMembers(
                    signedIn(maria.Id),
                    new List<PW_MemberInputDto>{ existing(leo.Id, 'Minor'), existing(maria.Id, 'Leader') }
                );
        }
        Assert.areEqual(2, views.size(), 'Leo and Maria should be listed');
        Assert.areEqual('Leo Rivera', views[0].name, 'Leo should be named');
        Assert.areEqual('Leader', views[1].role, 'Maria stays the leader');
        Assert.areEqual(2, membersOf(family.Id), 'Leo should join');
    }

    @IsTest
    static void addMyGroupMembersTakes20PeopleInOneCall() {
        Contact tom = person('Tom', 'Baker');
        PW_Volunteer_Group__c youth = ledGroup('Grace Church Youth', 'Faith Group', tom.Id);
        List<PW_MemberInputDto> inputs = new List<PW_MemberInputDto>();
        for (Integer i = 0; i < 20; i++) {
            PW_MemberInputDto adult = newPerson('Adult', 'Member ' + i, 'Member');
            adult.birthdate = Date.today().addYears(-30);
            inputs.add(adult);
        }
        List<PW_GroupMemberViewDto> views;
        System.runAs(userWith(new List<String>())) {
            Test.startTest();
            views = SERVICE.addMyGroupMembers(signedIn(tom.Id), inputs);
            Assert.isTrue(Limits.getQueries() <= 5, 'addMyGroupMembers should stay within 5 SOQL queries');
            Assert.isTrue(Limits.getDmlStatements() <= 3, 'addMyGroupMembers should stay within 3 DML statements');
            Assert.isTrue(Limits.getCpuTime() <= 1000, 'addMyGroupMembers should stay within 1000 ms of CPU');
            Test.stopTest();
        }
        Assert.areEqual(20, views.size(), 'The answer should list 20 members');
        Assert.areEqual(21, membersOf(youth.Id), 'The group should count Tom too');
    }

    @IsTest
    static void removeMyGroupMemberKeepsTheirContact() {
        Contact maria = person('Maria', 'Rivera');
        Contact carlos = person('Carlos', 'Rivera');
        PW_Volunteer_Group__c family = ledGroup('Rivera Family', 'Family', maria.Id);
        PW_Group_Member__c carlosMember = member(family.Id, carlos.Id, 'Member');
        PW_MyGroupDto mine;
        System.runAs(userWith(new List<String>())) {
            Test.startTest();
            mine = SERVICE.removeMyGroupMember(signedIn(maria.Id), carlosMember.Id);
            Assert.isTrue(Limits.getQueries() <= 4, 'removeMyGroupMember should stay within 4 SOQL queries');
            Assert.isTrue(Limits.getDmlStatements() <= 1, 'removeMyGroupMember should stay within 1 DML statement');
            Test.stopTest();
        }
        Assert.areEqual(1, mine.details.memberCount, 'Only Maria should be left');
        Assert.areEqual(maria.Id, mine.members[0].contactId, 'Maria should be the one left');
        Assert.areEqual(1, membersOf(family.Id), 'Carlos should be out of the group');
        Assert.areEqual(1, [SELECT COUNT() FROM Contact WHERE Id = :carlos.Id], 'Carlos\'s Contact should stay');
    }

    @IsTest
    static void removeMyGroupMemberRefusesOtherGroupsGoneMembersAndTheLeader() {
        Contact maria = person('Maria', 'Rivera');
        PW_Volunteer_Group__c family = groupLedBy('Rivera Family', 'Family', maria.Id);
        PW_Group_Member__c mariaMember = member(family.Id, maria.Id, 'Leader');
        Contact wei = person('Wei', 'Chen');
        PW_Volunteer_Group__c chen = ledGroup('Chen Family', 'Family', wei.Id);
        PW_Group_Member__c lin = member(chen.Id, person('Lin', 'Chen').Id, 'Member');
        PW_Identity identity = signedIn(maria.Id);
        System.runAs(userWith(new List<String>())) {
            Assert.areEqual(
                NOT_FOUND,
                refusal('removeMyGroupMember', identity, lin.Id),
                'Lin is in another group, which looks the same as a gone member'
            );
            Assert.areEqual(
                'PW_Error_Not_Found',
                refusal('removeMyGroupMember', identity, fakeId(PW_Group_Member__c.SObjectType)),
                'A gone member is not found'
            );
            Assert.areEqual(
                VALIDATION,
                refusal('removeMyGroupMember', identity, mariaMember.Id),
                'The leader cannot take themselves out'
            );
            Assert.areEqual(
                VALIDATION,
                refusal('removeMyGroupMember', identity, maria.Id),
                'A Contact Id is not a member Id'
            );
        }
        Assert.areEqual(2, membersOf(chen.Id), 'Lin should stay in her group');
    }

    @IsTest
    static void ageCountsWholeYears() {
        Date birthdate = Date.newInstance(2010, 6, 15);
        System.runAs(userWith(new List<String>())) {
            Assert.areEqual(
                15,
                PW_GroupsGroupsRules.ageOn(birthdate, Date.newInstance(2026, 6, 14)),
                'The day before a birthday is still the younger age'
            );
            Assert.areEqual(
                16,
                PW_GroupsGroupsRules.ageOn(birthdate, Date.newInstance(2026, 6, 15)),
                'A birthday adds a year'
            );
        }
    }
}
