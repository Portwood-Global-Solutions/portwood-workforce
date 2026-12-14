/**
 * The Groups part of the Groups service: groups and households, and their members
 * (score/contracts/groups.yaml).
 *
 * Staff operations run in user mode through PW_GroupsGroupsSelector. Portal operations act for the
 * resolved identity only: the group it leads, and the people it is guardian for or shares a managed
 * household with. They read and write through PW_GroupsGroupsSystem. The input and age rules are in
 * PW_GroupsGroupsRules, the portal-only rules (emails in use, adult leaders) in
 * PW_GroupsGroupsPortalRules, the guardian rules in PW_GroupsGroupsPlan, and the answers in
 * PW_GroupsGroupsViews.
 */
public with sharing class PW_GroupsGroupsService implements PW_IGroupsGroupsService {
    private static final Integer MAX_STAFF_MEMBERS = 100;
    private static final Integer MAX_PORTAL_MEMBERS = 20;

    private final PW_GroupsGroupsSelector selector = new PW_GroupsGroupsSelector();

    /**
     * Saves a group or household. A new group is Active. A group with a leader gets them as a Leader
     * member, on its first save or a later one; a group with no leader (A22) is saved with no members
     * and a blank leader name.
     * @param draft the group
     * @return the group at a glance
     */
    public PW_GroupViewDto saveGroup(PW_GroupDraftDto draft) {
        PW_GroupsGroupsRules.checkDraft(draft);
        Id leaderId = draft.leaderContactId;
        if (leaderId != null && selector.contactsById(new Set<Id>{ leaderId }).isEmpty()) {
            throw PW_GroupsGroupsRules.notFound('The leader is not a Contact the user can see');
        }
        Set<Id> memberContactIds = memberContactsOf(draft.groupId);
        PW_Volunteer_Group__c record = new PW_Volunteer_Group__c(
            Id = draft.groupId,
            Name = draft.name.trim(),
            PW_Group_Type__c = draft.kind,
            PW_Leader__c = leaderId,
            PW_Account__c = draft.accountId
        );
        if (draft.groupId == null) {
            record.PW_Active__c = true;
        }
        try {
            Database.upsert(record, AccessLevel.USER_MODE);
            PW_Group_Member__c leader = PW_GroupsGroupsRules.leaderMember(record.Id, leaderId, memberContactIds);
            if (leader != null) {
                Database.insert(leader, AccessLevel.USER_MODE);
            }
        } catch (DmlException error) {
            throw PW_GroupsGroupsRules.invalid(
                'The group could not be saved: ' + error.getDmlType(0) + ' ' + error.getDmlMessage(0)
            );
        }
        PW_Volunteer_Group__c saved = selector.groupsWithMembers(new Set<Id>{ record.Id })[0];
        PW_GroupViewDto view = PW_GroupsGroupsViews.groupView(saved, saved.PW_Members__r);
        view.leaderName = view.leaderName == null ? '' : view.leaderName;
        return view;
    }

    /**
     * Adds people to a group, by Contact or as new Contacts. A person already in the group is not
     * added twice; the answer still lists them.
     * @param groupId the group
     * @param members the people to add, at most 100
     * @return one entry per person
     */
    public List<PW_GroupMemberViewDto> addMembers(Id groupId, List<PW_MemberInputDto> members) {
        PW_GroupsGroupsRules.checkMembers(members, MAX_STAFF_MEMBERS);
        if (!PW_GroupsGroupsRules.isIdOf(groupId, PW_Volunteer_Group__c.SObjectType)) {
            throw PW_GroupsGroupsRules.invalid('A Volunteer Group Id is required');
        }
        List<PW_Volunteer_Group__c> groups = selector.groupsWithMembers(new Set<Id>{ groupId });
        if (groups.isEmpty()) {
            throw PW_GroupsGroupsRules.notFound('The group is missing or not one the user can see');
        }
        Set<Id> askedIds = PW_GroupsGroupsRules.contactIdsOf(members);
        Map<Id, Contact> known = selector.contactsById(askedIds);
        if (!known.keySet().containsAll(askedIds)) {
            throw PW_GroupsGroupsRules.notFound('A member is not a Contact the user can see');
        }
        PW_GroupsGroupsPlan plan = new PW_GroupsGroupsPlan(groups[0]).include(members, known);
        plan.requireGuardians();
        try {
            insertUserMode(plan.newContacts());
            insertUserMode(plan.newMembers());
        } catch (DmlException error) {
            throw PW_GroupsGroupsRules.invalid(
                'A member could not be saved: ' + error.getDmlType(0) + ' ' + error.getDmlMessage(0)
            );
        }
        return plan.views(selector.contactsWithCurrentWaiver(plan.contactIds()));
    }

    /**
     * The group or household the signed-in volunteer leads, with its members.
     * @param identity the resolved portal identity
     * @return the group and its members
     */
    public PW_MyGroupDto getMyGroup(PW_Identity identity) {
        return myGroup(PW_GroupsGroupsSystem.groupLedBy(identity), null);
    }

    /**
     * Adds people to the group the signed-in volunteer leads. Existing people may be added only when
     * the leader is their guardian or manages their household; any other Id answers Not Found. New
     * minors get the leader as their guardian when the leader is an adult, and new people join the
     * household the leader manages. A new person's email that any Contact already uses is refused,
     * and those refusals are limited per leader (red team RT-39 to RT-41).
     * @param identity the resolved portal identity
     * @param members the people to add, at most 20
     * @return one entry per person
     */
    public List<PW_GroupMemberViewDto> addMyGroupMembers(PW_Identity identity, List<PW_MemberInputDto> members) {
        PW_Volunteer_Group__c ledGroup = PW_GroupsGroupsSystem.groupLedBy(identity);
        PW_GroupsGroupsRules.checkMembers(members, MAX_PORTAL_MEMBERS);
        Contact leader = ledGroup.PW_Leader__r;
        Id householdId = leader.PW_Manages_Household__c == true ? leader.AccountId : null;
        Set<Id> askedIds = PW_GroupsGroupsRules.contactIdsOf(members);
        askedIds.remove(identity.contactId);
        Map<Id, Contact> known = PW_GroupsGroupsSystem.contactsInLeaderScope(askedIds, identity.contactId, householdId);
        if (!known.keySet().containsAll(askedIds)) {
            throw PW_GroupsGroupsRules.notFound('A member Id is outside the leader\'s group and household');
        }
        known.put(identity.contactId, leader);
        Id guardianId = PW_GroupsGroupsPortalRules.isAdultLeader(leader) ? identity.contactId : null;
        PW_GroupsGroupsPlan plan = new PW_GroupsGroupsPlan(ledGroup)
            .forNewPeople(householdId, guardianId)
            .include(members, known);
        plan.refuseYoungAccounts();
        plan.requireGuardians();
        PW_GroupsGroupsPortalRules.refuseTakenEmails(identity.contactId, members);
        PW_GroupsGroupsSystem.insertContacts(plan.newContacts());
        PW_GroupsGroupsSystem.insertMembers(plan.newMembers());
        return plan.views(PW_GroupsGroupsSystem.contactsWithCurrentWaiver(plan.contactIds()));
    }

    /**
     * Takes someone out of the group the signed-in volunteer leads. Their Contact stays. The leader
     * cannot take themselves out.
     * @param identity the resolved portal identity
     * @param memberId the Group Member to take out
     * @return the group and its remaining members
     */
    public PW_MyGroupDto removeMyGroupMember(PW_Identity identity, Id memberId) {
        PW_Volunteer_Group__c ledGroup = PW_GroupsGroupsSystem.groupLedBy(identity);
        if (!PW_GroupsGroupsRules.isIdOf(memberId, PW_Group_Member__c.SObjectType)) {
            throw PW_GroupsGroupsRules.invalid('A Group Member Id is required');
        }
        PW_Group_Member__c target = PW_GroupsGroupsSystem.memberOf(ledGroup, memberId);
        if (target.PW_Contact__c == identity.contactId) {
            throw PW_GroupsGroupsRules.invalid('The leader cannot take themselves out of their group');
        }
        PW_GroupsGroupsSystem.deleteMember(target);
        return myGroup(ledGroup, target.Id);
    }

    private Set<Id> memberContactsOf(Id groupId) {
        if (groupId == null) {
            return new Set<Id>();
        }
        List<PW_Volunteer_Group__c> existing = selector.groupsWithMembers(new Set<Id>{ groupId });
        if (existing.isEmpty()) {
            throw PW_GroupsGroupsRules.notFound('The group is not one the user can see');
        }
        return PW_GroupsGroupsViews.contactIdsOf(existing[0].PW_Members__r);
    }

    private static PW_MyGroupDto myGroup(PW_Volunteer_Group__c ledGroup, Id removedMemberId) {
        Set<Id> contactIds = PW_GroupsGroupsViews.contactIdsOf(
            PW_GroupsGroupsViews.membersOf(ledGroup, removedMemberId)
        );
        return PW_GroupsGroupsViews.myGroup(
            ledGroup,
            removedMemberId,
            PW_GroupsGroupsSystem.contactsWithCurrentWaiver(contactIds)
        );
    }

    private static void insertUserMode(List<SObject> records) {
        if (!records.isEmpty()) {
            Database.insert(records, AccessLevel.USER_MODE);
        }
    }
}
