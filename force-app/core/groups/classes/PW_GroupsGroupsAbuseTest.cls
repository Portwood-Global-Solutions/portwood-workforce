/**
 * Abuse tests for the portal and staff group paths (GRP-017, red team RT-39 to RT-41): a leader
 * cannot take another volunteer's email or ask about emails without limit, a leader who is not an
 * adult is never made a guardian, and Ids outside the caller's reach answer Not Found, the same as
 * missing ones. The red team's own rt methods stay in tests/security (PW_RedTeamGroupsTest).
 *
 * Portal paths run as a user with no object access, the way a portal request reaches the service,
 * with the identity PW_IdentityResolver would resolve. Records come from PW_TestDataFactory.
 */
@IsTest(
    testFor='ApexClass:PW_GroupsGroupsService, ApexClass:PW_GroupsGroupsPortalRules, ApexClass:PW_GroupsGroupsSystem, ApexClass:PW_GroupsGroupsRules'
)
private class PW_GroupsGroupsAbuseTest {
    private static final String EMAIL_TAKEN = 'PW_Error_Grp_Email_Taken';
    private static final String NOT_FOUND = 'PW_Error_Not_Found';
    private static final String NEEDS_GUARDIAN = 'PW_Error_Grp_Minor_Needs_Guardian';
    private static final PW_GroupsGroupsService SERVICE = new PW_GroupsGroupsService();

    private static User noAccessUser() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
    }

    // A volunteer with an email made from their name and an age (null for no Birthdate).
    private static Contact volunteer(String fullName, Integer years) {
        PW_TestDataFactoryPeople.ContactBuilder builder = PW_TestDataFactory.contact()
            .put('FirstName', fullName.substringBefore(' '))
            .put('LastName', fullName.substringAfter(' '))
            .put('Email', fullName.replace(' ', '.').toLowerCase() + '@example.org');
        if (years != null) {
            builder.withAge(years);
        } else {
            builder.put('Birthdate', null);
        }
        return builder.insertMany(1)[0];
    }

    // A family group led by a Contact, with the leader as its Leader member.
    private static PW_Volunteer_Group__c familyOf(Contact leader) {
        PW_Volunteer_Group__c family = PW_TestDataFactoryPeople.volunteerGroup()
            .withLeader(leader.Id)
            .put('Name', leader.LastName + ' Family')
            .put('PW_Group_Type__c', 'Family')
            .put('PW_Active__c', true)
            .insertMany(1)[0];
        join(family.Id, leader.Id, 'Leader');
        return family;
    }

    private static PW_Group_Member__c join(Id groupId, Id contactId, String role) {
        return PW_TestDataFactoryPeople.groupMember()
            .withVolunteerGroup(groupId)
            .withContact(contactId)
            .put('PW_Member_Type__c', role)
            .insertMany(1)[0];
    }

    // A new person for the portal call: role Member when years is 18 or more, else Minor.
    private static PW_MemberInputDto newcomer(String firstName, Integer years, String email) {
        PW_MemberInputDto input = new PW_MemberInputDto();
        input.firstName = firstName;
        input.lastName = 'Guest';
        input.role = years >= 18 ? 'Member' : 'Minor';
        input.birthdate = Date.today().addYears(-years);
        input.email = email;
        return input;
    }

    private static String addAs(Id leaderId, List<PW_MemberInputDto> people) {
        try {
            SERVICE.addMyGroupMembers(new PW_Identity(leaderId, PW_Identity.MODE_MAGIC_LINK, null), people);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    private static String staffRefusal(Id groupId, PW_GroupDraftDto draft, List<PW_MemberInputDto> members) {
        try {
            if (draft != null) {
                SERVICE.saveGroup(draft);
            } else {
                SERVICE.addMembers(groupId, members);
            }
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    private static Id fakeId(Schema.SObjectType objectType) {
        return objectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000009';
    }

    private static Integer guests() {
        return [SELECT COUNT() FROM Contact WHERE LastName = 'Guest'];
    }

    @IsTest
    static void anEmailInUseInAnyCaseOrWithSpacesIsRefusedAndNothingIsSaved() {
        Contact maria = volunteer('Maria Rivera', 40);
        PW_Volunteer_Group__c rivera = familyOf(maria);
        volunteer('Ana Ruiz', 30);
        String answer;
        System.runAs(noAccessUser()) {
            answer = addAs(maria.Id, new List<PW_MemberInputDto>{ newcomer('Ana', 30, ' Ana.Ruiz@Example.org ') });
        }
        Assert.areEqual(EMAIL_TAKEN, answer, 'An email another Contact uses is refused');
        Assert.areEqual(0, guests(), 'No Contact is saved');
        Assert.areEqual(1, [SELECT COUNT() FROM Contact WHERE Email = 'ana.ruiz@example.org'], 'Only Ana has it');
        Assert.areEqual(
            1,
            [SELECT COUNT() FROM PW_Group_Member__c WHERE PW_Volunteer_Group__c = :rivera.Id],
            'No Group Member is saved'
        );
    }

    @IsTest
    static void twoNewPeopleWithOneEmailAndTheLeadersOwnEmailAreRefused() {
        Contact maria = volunteer('Maria Rivera', 40);
        familyOf(maria);
        String twins;
        String own;
        System.runAs(noAccessUser()) {
            twins = addAs(
                maria.Id,
                new List<PW_MemberInputDto>{
                    newcomer('Sam', 30, 'same@example.org'),
                    newcomer('Pat', 31, 'SAME@example.org')
                }
            );
            own = addAs(maria.Id, new List<PW_MemberInputDto>{ newcomer('Mia', 20, maria.Email) });
        }
        Assert.areEqual(EMAIL_TAKEN, twins, 'Two new people may not share an email');
        Assert.areEqual(EMAIL_TAKEN, own, 'A new person may not take the leader\'s email');
        Assert.areEqual(0, guests(), 'No Contact is saved');
    }

    @IsTest
    static void theSixthEmailInUseAndAnyEmailAfterItAreRateLimited() {
        Contact maria = volunteer('Maria Rivera', 40);
        familyOf(maria);
        List<Contact> guessed = PW_TestDataFactory.contact().withAge(30).insertMany(6);
        List<String> emails = new List<String>();
        for (Contact other : [SELECT Email FROM Contact WHERE Id IN :guessed]) {
            emails.add(other.Email);
        }
        List<String> answers = new List<String>();
        System.runAs(noAccessUser()) {
            for (String email : emails) {
                answers.add(addAs(maria.Id, new List<PW_MemberInputDto>{ newcomer('Guess', 30, email) }));
            }
            answers.add(addAs(maria.Id, new List<PW_MemberInputDto>{ newcomer('New', 30, 'nobody.yet@example.org') }));
        }
        Assert.areEqual(6, new Set<String>(emails).size(), 'Six different emails in use');
        for (Integer i = 0; i < 5; i++) {
            Assert.areEqual(EMAIL_TAKEN, answers[i], 'The first 5 answers say the email is taken');
        }
        Assert.areEqual(PW_Exception.LABEL_RATE_LIMITED, answers[5], 'The 6th is rate limited');
        Assert.areEqual(PW_Exception.LABEL_RATE_LIMITED, answers[6], 'An unused email is rate limited too');
        Assert.areEqual(0, guests(), 'No Contact is saved');
    }

    @IsTest
    static void anUnusedEmailWithinTheLimitIsAdded() {
        Contact maria = volunteer('Maria Rivera', 40);
        familyOf(maria);
        Contact omar = volunteer('Omar Diaz', 30);
        String taken;
        String added;
        System.runAs(noAccessUser()) {
            taken = addAs(maria.Id, new List<PW_MemberInputDto>{ newcomer('Guess', 30, omar.Email) });
            added = addAs(maria.Id, new List<PW_MemberInputDto>{ newcomer('Nia', 30, 'nia.new@example.org') });
        }
        Assert.areEqual(EMAIL_TAKEN, taken, 'The used email is refused');
        Assert.isNull(added, 'The unused email is added');
        Assert.areEqual(1, [SELECT COUNT() FROM Contact WHERE Email = 'nia.new@example.org'], 'Nia has her email');
    }

    @IsTest
    static void aLeaderWhoIsNotAnAdultIsNotMadeAGuardian() {
        Contact pam = volunteer('Pam Young', 50);
        Contact tess = PW_TestDataFactory.contact()
            .withAge(20)
            .put('FirstName', 'Tess')
            .put('LastName', 'Young')
            .put('PW_Guardian__c', pam.Id)
            .insertMany(1)[0];
        familyOf(tess);
        Contact teen = volunteer('Teo Lopez', 16);
        familyOf(teen);
        Map<Id, String> answers = new Map<Id, String>();
        System.runAs(noAccessUser()) {
            for (Id leaderId : new List<Id>{ tess.Id, teen.Id }) {
                answers.put(leaderId, addAs(leaderId, new List<PW_MemberInputDto>{ newcomer('Kit', 6, null) }));
            }
        }
        Assert.areEqual(NEEDS_GUARDIAN, answers.get(tess.Id), 'A leader with a Guardian is not made one');
        Assert.areEqual(NEEDS_GUARDIAN, answers.get(teen.Id), 'A 16-year-old leader is not made one');
        Assert.areEqual(
            0,
            [SELECT COUNT() FROM Contact WHERE PW_Guardian__c IN :answers.keySet()],
            'Nobody gets them as Guardian'
        );
        Assert.areEqual(0, guests(), 'No Contact is saved');
    }

    @IsTest
    static void aLeaderWithNoBirthdateIsMadeTheGuardian() {
        PW_GroupsGroupsRules.guardianAgeOverride = 18;
        Contact maria = volunteer('Maria Rivera', null);
        PW_Volunteer_Group__c rivera = familyOf(maria);
        String answer;
        System.runAs(noAccessUser()) {
            answer = addAs(maria.Id, new List<PW_MemberInputDto>{ newcomer('Leo', 15, null) });
        }
        Assert.isNull(answer, 'Leo is added');
        Contact leo = [SELECT Id, PW_Guardian__c FROM Contact WHERE FirstName = 'Leo' AND LastName = 'Guest'];
        Assert.areEqual(maria.Id, leo.PW_Guardian__c, 'Maria is Leo\'s guardian');
        Assert.areEqual(
            'Minor',
            [
                SELECT PW_Member_Type__c
                FROM PW_Group_Member__c
                WHERE PW_Contact__c = :leo.Id AND PW_Volunteer_Group__c = :rivera.Id
            ]
            .PW_Member_Type__c,
            'Leo is a Minor member'
        );
    }

    @IsTest
    static void outsideIdsAnswerTheSameAsGoneOnesWithTheSameQueries() {
        Contact maria = volunteer('Maria Rivera', 40);
        familyOf(maria);
        PW_Volunteer_Group__c chen = familyOf(volunteer('Wei Chen', 41));
        Contact lin = volunteer('Lin Chen', 39);
        PW_Group_Member__c linMember = join(chen.Id, lin.Id, 'Member');
        PW_Identity identity = new PW_Identity(maria.Id, PW_Identity.MODE_MAGIC_LINK, null);
        List<PW_Exception> errors = new List<PW_Exception>();
        List<Integer> queries = new List<Integer>();
        String outsideContact;
        System.runAs(noAccessUser()) {
            for (Id memberId : new List<Id>{ linMember.Id, fakeId(PW_Group_Member__c.SObjectType) }) {
                Integer before = Limits.getQueries();
                try {
                    SERVICE.removeMyGroupMember(identity, memberId);
                } catch (PW_Exception error) {
                    errors.add(error);
                }
                queries.add(Limits.getQueries() - before);
            }
            PW_MemberInputDto byId = newcomer('Lin', 39, null);
            byId.contactId = lin.Id;
            outsideContact = addAs(maria.Id, new List<PW_MemberInputDto>{ byId });
        }
        Assert.areEqual(2, errors.size(), 'Both removals are refused');
        Assert.areEqual(NOT_FOUND, errors[0].getLabelKey(), 'Another group\'s member is not found');
        Assert.areEqual(errors[1].getLabelKey(), errors[0].getLabelKey(), 'The same label');
        Assert.areEqual(errors[1].getUserMessage(), errors[0].getUserMessage(), 'The same message');
        Assert.areEqual(queries[1], queries[0], 'The same number of queries');
        Assert.areEqual(NOT_FOUND, outsideContact, 'Another family\'s Contact is not found');
        Assert.areEqual(
            2,
            [SELECT COUNT() FROM PW_Group_Member__c WHERE PW_Volunteer_Group__c = :chen.Id],
            'Chen Family is unchanged'
        );
    }

    @IsTest
    static void staffGetNotFoundForAGroupOrPersonTheyCannotSee() {
        Contact maria = volunteer('Maria Rivera', 40);
        PW_Volunteer_Group__c rivera = familyOf(maria);
        PW_GroupDraftDto hiddenLeader = new PW_GroupDraftDto();
        hiddenLeader.name = 'North Crew';
        hiddenLeader.kind = 'Community Group';
        hiddenLeader.leaderContactId = maria.Id;
        PW_GroupDraftDto hiddenGroup = new PW_GroupDraftDto();
        hiddenGroup.name = 'South Crew';
        hiddenGroup.kind = 'Family';
        hiddenGroup.groupId = fakeId(PW_Volunteer_Group__c.SObjectType);
        Contact sam = volunteer('Sam South', 30);
        PW_MemberInputDto samById = newcomer('Sam', 30, null);
        samById.contactId = sam.Id;
        List<PW_MemberInputDto> ben = new List<PW_MemberInputDto>{ newcomer('Ben', 30, null) };
        Map<String, String> answers = new Map<String, String>();
        // Contacts with no Account are private to their owner, so a coordinator sees neither Maria nor
        // Sam; a group that is gone looks the same as one sharing hides.
        System.runAs(PW_TestDataFactory.createUser(
            'Minimum Access - Salesforce',
            new List<String>{ 'PW_Coordinator' }
        )) {
            answers.put('saveGroup hidden leader', staffRefusal(null, hiddenLeader, null));
            answers.put('saveGroup hidden group', staffRefusal(null, hiddenGroup, null));
            answers.put('addMembers hidden group', staffRefusal(hiddenGroup.groupId, null, ben));
            answers.put(
                'addMembers hidden Contact',
                staffRefusal(rivera.Id, null, new List<PW_MemberInputDto>{ samById })
            );
        }
        for (String attempt : answers.keySet()) {
            Assert.areEqual(NOT_FOUND, answers.get(attempt), attempt);
        }
        Assert.areEqual(1, [SELECT COUNT() FROM PW_Volunteer_Group__c], 'No group is made');
        Assert.areEqual(1, [SELECT COUNT() FROM PW_Group_Member__c], 'No member is made');
    }

    @IsTest
    static void bulkTwentyNewPeopleWithUnusedEmailsAmong200Contacts() {
        List<Contact> crowd = PW_TestDataFactory.createContacts(200);
        Contact tom = volunteer('Tom Baker', 45);
        PW_Volunteer_Group__c youth = familyOf(tom);
        List<PW_MemberInputDto> inputs = new List<PW_MemberInputDto>();
        for (Integer i = 0; i < 20; i++) {
            inputs.add(newcomer('Adult' + i, 30, 'adult' + i + '.new@example.org'));
        }
        String answer;
        System.runAs(noAccessUser()) {
            Test.startTest();
            answer = addAs(tom.Id, inputs);
            Assert.isTrue(Limits.getQueries() <= 12, 'addMyGroupMembers stays within 12 SOQL queries');
            Assert.isTrue(Limits.getDmlStatements() <= 7, 'addMyGroupMembers stays within 7 DML statements');
            Test.stopTest();
        }
        Assert.areEqual(200, crowd.size(), '200 other Contacts exist');
        Assert.isNull(answer, 'All 20 are added');
        Assert.areEqual(
            21,
            [SELECT COUNT() FROM PW_Group_Member__c WHERE PW_Volunteer_Group__c = :youth.Id],
            'Tom and 20 new people'
        );
    }
}
