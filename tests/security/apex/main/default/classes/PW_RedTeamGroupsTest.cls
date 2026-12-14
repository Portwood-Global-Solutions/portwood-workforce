/**
 * GRP-010 red team pass over the portal group paths: Groups.getMyGroup, Groups.addMyGroupMembers, and
 * Groups.removeMyGroupMember (findings GRP-RT-01 to GRP-RT-03). Each rt method asserts the secure
 * behavior, so it FAILS until its finding is fixed in GRP-001's files; after that it stays as a
 * regression test (move it into the owning package with the fix). Each guard method is an attack
 * that was tried and held, kept so it keeps holding.
 *
 * The service is called as a user with no object access, the way a portal request reaches it, with
 * the identity PW_IdentityResolver would resolve. Records come from PW_TestDataFactory.
 */
@IsTest(
    testFor='ApexClass:PW_GroupsGroupsService, ApexClass:PW_GroupsGroupsSystem, ApexClass:PW_GroupsGroupsPlan, ApexClass:PW_GroupsGroupsRules'
)
private class PW_RedTeamGroupsTest {
    private static final PW_GroupsGroupsService SERVICE = new PW_GroupsGroupsService();

    private static User portalRequest() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
    }

    private static PW_Identity signedIn(Id contactId) {
        return new PW_Identity(contactId, PW_Identity.MODE_MAGIC_LINK, null);
    }

    private static Contact person(String firstName, String lastName, Integer years) {
        return PW_TestDataFactory.contact()
            .withAge(years)
            .put('FirstName', firstName)
            .put('LastName', lastName)
            .put('Email', firstName.toLowerCase() + '.' + lastName.toLowerCase() + '@example.org')
            .insertMany(1)[0];
    }

    private static PW_Volunteer_Group__c ledGroup(String name, Id leaderId) {
        PW_Volunteer_Group__c record = PW_TestDataFactoryPeople.volunteerGroup()
            .withLeader(leaderId)
            .put('Name', name)
            .put('PW_Group_Type__c', 'Family')
            .put('PW_Active__c', true)
            .insertMany(1)[0];
        member(record.Id, leaderId, 'Leader');
        return record;
    }

    private static PW_Group_Member__c member(Id groupId, Id contactId, String role) {
        return PW_TestDataFactoryPeople.groupMember()
            .withVolunteerGroup(groupId)
            .withContact(contactId)
            .put('PW_Member_Type__c', role)
            .insertMany(1)[0];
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
        input.firstName = 'Some';
        input.lastName = 'One';
        input.role = role;
        return input;
    }

    private static String refusal(Id leaderId, List<PW_MemberInputDto> members) {
        try {
            SERVICE.addMyGroupMembers(signedIn(leaderId), members);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    /**
     * GRP-RT-01 (High): a group leader can add a "new" member with any email address, including one
     * that already belongs to another volunteer. Sign-in finds a volunteer by email and, when several
     * Contacts share it, picks the most recently changed one (PW_IdentitySystem.contactIdsByEmail).
     * So after the leader's call, the victim's own magic link signs them in to the Contact the leader
     * just made, in the leader's group: their bookings, waivers, and profile land on that Contact
     * instead of their own. The profile and email-change paths refuse an email another Contact uses;
     * this path should too, or must never make a second Contact for an email that is taken.
     */
    @IsTest
    static void rtALeaderCannotTakeOverAnotherVolunteersEmail() {
        Contact maria = person('Maria', 'Rivera', 40);
        ledGroup('Rivera Family', maria.Id);
        Contact ana = person('Ana', 'Ruiz', 30);
        PW_MemberInputDto shadow = newPerson('Ana', 'Ruiz', 'Member');
        shadow.email = ana.Email;
        System.runAs(portalRequest()) {
            refusal(maria.Id, new List<PW_MemberInputDto>{ shadow });
        }
        String key = PW_Digest.normalizeEmail(ana.Email);
        Assert.areEqual(
            ana.Id,
            PW_IdentitySystem.contactIdsByEmail(new Set<String>{ key }).get(key),
            'GRP-RT-01: sign-in for Ana\'s email now lands on the Contact the group leader made'
        );
        Assert.areEqual(
            1,
            [SELECT COUNT() FROM Contact WHERE Email = :ana.Email],
            'GRP-RT-01: a second Contact took Ana\'s email'
        );
    }

    /**
     * GRP-RT-02 (High): a minor who leads a group becomes the guardian of every minor they add. A
     * 15-year-old leader adds a 6-year-old as a Minor; the child is saved with the 15-year-old as
     * Guardian, so the teen signs waivers and books shifts for a young child. The guardian a new minor
     * gets must be an adult (not a minor under Age Needing a Guardian).
     */
    @IsTest
    static void rtAMinorLeaderIsNotMadeAGuardian() {
        Contact teen = person('Tess', 'Young', 15);
        ledGroup('Young Family', teen.Id);
        PW_MemberInputDto child = newPerson('Kit', 'Young', 'Minor');
        child.birthdate = Date.today().addYears(-6);
        String answer;
        System.runAs(portalRequest()) {
            answer = refusal(teen.Id, new List<PW_MemberInputDto>{ child });
        }
        Assert.areEqual(
            0,
            [SELECT COUNT() FROM Contact WHERE PW_Guardian__c = :teen.Id],
            'GRP-RT-02: a 15-year-old leader was made the guardian of a 6-year-old'
        );
        Assert.areEqual('PW_Error_Grp_Minor_Needs_Guardian', answer, 'GRP-RT-02: refused as needing a guardian');
    }

    /**
     * GRP-RT-03a (Medium): an Id outside the leader's group or household is refused with
     * PW_Error_Not_Authorized, which answers 401 and makes the portal sign the leader out. A21 and
     * GRP-001's guest test plan say an out-of-scope record answers PW_Error_Not_Found.
     */
    @IsTest
    static void rtAnOutsideContactIdAnswersNotFound() {
        Contact maria = person('Maria', 'Rivera', 40);
        ledGroup('Rivera Family', maria.Id);
        Contact ana = person('Ana', 'Ruiz', 30);
        String answer;
        System.runAs(portalRequest()) {
            answer = refusal(maria.Id, new List<PW_MemberInputDto>{ existing(ana.Id, 'Member') });
        }
        Assert.areEqual('PW_Error_Not_Found', answer, 'GRP-RT-03a: an outside Contact Id signs the leader out');
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Group_Member__c WHERE PW_Contact__c = :ana.Id], 'Ana not added');
    }

    /**
     * GRP-RT-03b (Medium): removeMyGroupMember answers PW_Error_Not_Authorized (401, signs out) for a
     * member of another group but PW_Error_Not_Found (404) for one that is gone, so a leader can tell
     * whether any Group Member Id exists in another family's group. Both should answer Not Found (A21).
     */
    @IsTest
    static void rtAnotherGroupsMemberLooksTheSameAsAMissingOne() {
        Contact maria = person('Maria', 'Rivera', 40);
        ledGroup('Rivera Family', maria.Id);
        Contact wei = person('Wei', 'Chen', 41);
        PW_Volunteer_Group__c chen = ledGroup('Chen Family', wei.Id);
        Contact lin = person('Lin', 'Chen', 39);
        PW_Group_Member__c linMember = member(chen.Id, lin.Id, 'Member');
        String answer;
        System.runAs(portalRequest()) {
            try {
                SERVICE.removeMyGroupMember(signedIn(maria.Id), linMember.Id);
            } catch (PW_Exception error) {
                answer = error.getLabelKey();
            }
        }
        Assert.areEqual(
            'PW_Error_Not_Found',
            answer,
            'GRP-RT-03b: another family\'s member answers differently from a missing one'
        );
        Assert.areEqual(
            1,
            [SELECT COUNT() FROM PW_Group_Member__c WHERE Id = :linMember.Id],
            'Lin stays in Chen Family'
        );
    }

    /** Guard: a leader who leads nothing sees no group, not another family's. */
    @IsTest
    static void guardGetMyGroupNeverServesAnotherFamily() {
        Contact maria = person('Maria', 'Rivera', 40);
        Contact wei = person('Wei', 'Chen', 41);
        PW_Volunteer_Group__c chen = ledGroup('Chen Family', wei.Id);
        member(chen.Id, maria.Id, 'Member');
        String answer;
        System.runAs(portalRequest()) {
            try {
                SERVICE.getMyGroup(signedIn(maria.Id));
            } catch (PW_Exception error) {
                answer = error.getLabelKey();
            }
        }
        Assert.areEqual('PW_Error_Grp_Not_Leader', answer, 'A plain member of Chen Family cannot open it');
    }

    /** Guard: a group that staff turned off is not served to its old leader. */
    @IsTest
    static void guardAnInactiveGroupIsNotServed() {
        Contact maria = person('Maria', 'Rivera', 40);
        PW_Volunteer_Group__c rivera = ledGroup('Rivera Family', maria.Id);
        rivera.PW_Active__c = false;
        update rivera;
        String answer;
        System.runAs(portalRequest()) {
            answer = refusal(maria.Id, new List<PW_MemberInputDto>{ newPerson('New', 'Person', 'Member') });
        }
        Assert.areEqual('PW_Error_Grp_Not_Leader', answer, 'An inactive group takes no members');
    }

    /** Guard: a kiosk session (no self scope) is refused before any query. */
    @IsTest
    static void guardAKioskSessionIsRefusedBeforeAnyQuery() {
        Contact maria = person('Maria', 'Rivera', 40);
        ledGroup('Rivera Family', maria.Id);
        String answer;
        Integer queries;
        System.runAs(portalRequest()) {
            Integer before = Limits.getQueries();
            try {
                SERVICE.getMyGroup(new PW_Identity(maria.Id, PW_Identity.MODE_KIOSK, null));
            } catch (PW_Exception error) {
                answer = error.getLabelKey();
            }
            queries = Limits.getQueries() - before;
        }
        Assert.areEqual(PW_Exception.LABEL_NOT_AUTHORIZED, answer, 'Kiosk scope refused');
        Assert.areEqual(0, queries, 'No query before the refusal');
    }

    /** Guard: a list over 20, or a field past its length, is refused whole and saves nothing. */
    @IsTest
    static void guardOversizedListsAndFieldsAreRefused() {
        Contact maria = person('Maria', 'Rivera', 40);
        ledGroup('Rivera Family', maria.Id);
        List<PW_MemberInputDto> many = new List<PW_MemberInputDto>();
        for (Integer i = 0; i < 21; i++) {
            many.add(newPerson('Extra' + i, 'Rivera', 'Member'));
        }
        PW_MemberInputDto longName = newPerson('A', 'R'.repeat(81), 'Member');
        PW_MemberInputDto badEmail = newPerson('Bad', 'Email', 'Member');
        badEmail.email = 'x'.repeat(75) + '@example.org';
        PW_MemberInputDto badRole = newPerson('Bad', 'Role', 'Owner');
        Map<String, String> answers = new Map<String, String>();
        System.runAs(portalRequest()) {
            answers.put('21 members', refusal(maria.Id, many));
            answers.put('long last name', refusal(maria.Id, new List<PW_MemberInputDto>{ longName }));
            answers.put('long email', refusal(maria.Id, new List<PW_MemberInputDto>{ badEmail }));
            answers.put('unknown role', refusal(maria.Id, new List<PW_MemberInputDto>{ badRole }));
            answers.put('no members', refusal(maria.Id, new List<PW_MemberInputDto>()));
        }
        for (String attack : answers.keySet()) {
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, answers.get(attack), attack);
        }
        Assert.areEqual(1, [SELECT COUNT() FROM PW_Group_Member__c], 'Only Maria is in a group');
    }

    /** Guard: a minor in the leader's household whose guardian is someone else is not taken. */
    @IsTest
    static void guardAnotherParentsMinorNeedsTheirGuardian() {
        // The household is made directly, so the guard does not depend on the Make Households setting.
        Account household = PW_TestDataFactory.createAccounts(1)[0];
        Contact maria = PW_TestDataFactory.contact()
            .withAge(40)
            .put('FirstName', 'Maria')
            .put('LastName', 'Rivera')
            .put('PW_Manages_Household__c', true)
            .put('AccountId', household.Id)
            .insertMany(1)[0];
        maria = [SELECT Id, AccountId FROM Contact WHERE Id = :maria.Id];
        ledGroup('Rivera Family', maria.Id);
        Contact other = person('Omar', 'Rivera', 42);
        Contact leo = PW_TestDataFactory.contact()
            .withAge(15)
            .put('FirstName', 'Leo')
            .put('LastName', 'Rivera')
            .put('PW_Guardian__c', other.Id)
            .put('AccountId', maria.AccountId)
            .insertMany(1)[0];
        String answer;
        System.runAs(portalRequest()) {
            answer = refusal(maria.Id, new List<PW_MemberInputDto>{ existing(leo.Id, 'Minor') });
        }
        Assert.isNotNull(maria.AccountId, 'Maria has a household');
        Assert.areEqual('PW_Error_Grp_Minor_Needs_Guardian', answer, 'Leo\'s own guardian is not in the group');
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Group_Member__c WHERE PW_Contact__c = :leo.Id], 'Leo not added');
    }

    /** Guard: an existing household child under 13 cannot be added as an adult member. */
    @IsTest
    static void guardAYoungHouseholdChildIsNotAnAdult() {
        Account household = PW_TestDataFactory.createAccounts(1)[0];
        Contact maria = PW_TestDataFactory.contact()
            .withAge(40)
            .put('FirstName', 'Maria')
            .put('LastName', 'Rivera')
            .put('PW_Manages_Household__c', true)
            .put('AccountId', household.Id)
            .insertMany(1)[0];
        maria = [SELECT Id, AccountId FROM Contact WHERE Id = :maria.Id];
        ledGroup('Rivera Family', maria.Id);
        Contact sofia = PW_TestDataFactory.contact()
            .withAge(10)
            .put('FirstName', 'Sofia')
            .put('LastName', 'Rivera')
            .put('PW_Guardian__c', maria.Id)
            .put('AccountId', maria.AccountId)
            .insertMany(1)[0];
        String answer;
        System.runAs(portalRequest()) {
            answer = refusal(maria.Id, new List<PW_MemberInputDto>{ existing(sofia.Id, 'Member') });
        }
        Assert.isNotNull(maria.AccountId, 'Maria has a household');
        Assert.areEqual('PW_Error_Grp_Too_Young', answer, 'A 10-year-old is added only as a Minor');
    }

    /** Guard: the leader cannot take themselves out and leave the group without a leader. */
    @IsTest
    static void guardTheLeaderCannotRemoveThemselves() {
        Contact maria = person('Maria', 'Rivera', 40);
        PW_Volunteer_Group__c rivera = ledGroup('Rivera Family', maria.Id);
        Id leaderMember = [SELECT Id FROM PW_Group_Member__c WHERE PW_Volunteer_Group__c = :rivera.Id].Id;
        String answer;
        System.runAs(portalRequest()) {
            try {
                SERVICE.removeMyGroupMember(signedIn(maria.Id), leaderMember);
            } catch (PW_Exception error) {
                answer = error.getLabelKey();
            }
        }
        Assert.isNotNull(answer, 'Refused');
        Assert.areEqual(1, [SELECT COUNT() FROM PW_Group_Member__c WHERE Id = :leaderMember], 'Maria stays');
    }
}
