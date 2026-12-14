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
     * member, on its first save or a later one; a leader who is already a member becomes the Leader
     * member, and whoever led before becomes a Member (A46). A group with no leader (A22) is saved
     * with no members and a blank leader name.
     * @param draft the group
     * @return the group at a glance
     */
    public PW_GroupViewDto saveGroup(PW_GroupDraftDto draft) {
        PW_GroupsGroupsRules.checkDraft(draft);
        Id leaderId = draft.leaderContactId;
        if (leaderId != null && selector.contactsById(new Set<Id>{ leaderId }).isEmpty()) {
            throw PW_GroupsGroupsRules.notFound('The leader is not a Contact the user can see');
        }
        List<PW_Group_Member__c> existingMembers = membersBefore(draft.groupId);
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
            List<PW_Group_Member__c> changes = PW_GroupsGroupsLeaders.leaderChanges(
                record.Id,
                leaderId,
                existingMembers
            );
            if (!changes.isEmpty()) {
                Database.upsert(changes, AccessLevel.USER_MODE);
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
        return PW_GroupsGroupsPortalReads.myGroup(PW_GroupsGroupsSystem.groupLedBy(identity), 0);
    }

    /**
     * Adds people to the group the signed-in volunteer leads. Existing people may be added only when
     * the leader is their guardian or manages their household; any other Id answers Not Found. New
     * minors get the leader as their guardian when the leader is an adult, and new people join the
     * household the leader manages. A new person's email that any Contact already uses is refused,
     * and those refusals are limited per leader (red team RT-39 to RT-41). Every new person needs a
     * birthdate, the role is Member or Minor, and calls that make new people are limited per leader;
     * existing members are read only for the Contacts the call names (RT-42 to RT-44).
     * @param identity the resolved portal identity
     * @param members the people to add, at most 20
     * @return one entry per person
     */
    public List<PW_GroupMemberViewDto> addMyGroupMembers(PW_Identity identity, List<PW_MemberInputDto> members) {
        PW_Volunteer_Group__c ledGroup = PW_GroupsGroupsSystem.groupLedBy(identity);
        PW_GroupsGroupsRules.checkMembers(members, MAX_PORTAL_MEMBERS);
        PW_GroupsGroupsPortalRules.checkMembers(members);
        Contact leader = ledGroup.PW_Leader__r;
        Id householdId = leader.PW_Manages_Household__c == true ? leader.AccountId : null;
        Map<Id, Contact> known = PW_GroupsGroupsPortalReads.knownInScope(members, identity.contactId, householdId);
        known.put(identity.contactId, leader);
        Id guardianId = PW_GroupsGroupsPortalRules.isAdultLeader(leader) ? identity.contactId : null;
        PW_GroupsGroupsPlan plan = new PW_GroupsGroupsPlan(
                ledGroup,
                PW_GroupsGroupsPortalReads.existingMembersFor(ledGroup, known)
            )
            .forNewPeople(householdId, guardianId)
            .include(members, known);
        plan.refuseYoungAccounts();
        plan.requireGuardians();
        PW_GroupsGroupsPortalRules.refuseTakenEmails(identity.contactId, members);
        List<Contact> newPeople = plan.newContacts();
        if (!newPeople.isEmpty()) {
            PW_GroupsGroupsPortalRules.countNewPeople(identity.contactId);
        }
        PW_GroupsGroupsSystem.insertContacts(newPeople);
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
        PW_Group_Member__c target = PW_GroupsGroupsSystem.memberInGroup(ledGroup.Id, memberId);
        if (target.PW_Contact__c == identity.contactId) {
            throw PW_GroupsGroupsRules.invalid('The leader cannot take themselves out of their group');
        }
        PW_GroupsGroupsSystem.deleteMember(target);
        return PW_GroupsGroupsPortalReads.myGroup(ledGroup, 1);
    }

    private List<PW_Group_Member__c> membersBefore(Id groupId) {
        if (groupId == null) {
            return new List<PW_Group_Member__c>();
        }
        List<PW_Volunteer_Group__c> existing = selector.groupsWithMembers(new Set<Id>{ groupId });
        if (existing.isEmpty()) {
            throw PW_GroupsGroupsRules.notFound('The group is not one the user can see');
        }
        return existing[0].PW_Members__r;
    }

    private static void insertUserMode(List<SObject> records) {
        if (!records.isEmpty()) {
            Database.insert(records, AccessLevel.USER_MODE);
        }
    }
}
