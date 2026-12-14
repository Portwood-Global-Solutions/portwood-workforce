/**
 * The reads behind the portal group answers (GRP-018, red team RT-41 and RT-42): which named Contacts
 * are in the leader's reach, which of them are already members, and the capped member list with its
 * full count. The group is never read whole. Reads go through PW_GroupsGroupsSystem.
 */
public inherited sharing class PW_GroupsGroupsPortalReads {
    private static final Integer MAX_SHOWN_MEMBERS = 200;

    /**
     * The Contacts a portal call names by Id, each one checked to be in the leader's reach; any
     * other Id answers Not Found (RT-41).
     * @param members the people to add
     * @param leaderId the signed-in leader's Contact
     * @param householdId the household the leader manages, or null
     * @return the named Contacts, by Id
     */
    public static Map<Id, Contact> knownInScope(List<PW_MemberInputDto> members, Id leaderId, Id householdId) {
        Set<Id> askedIds = PW_GroupsGroupsRules.contactIdsOf(members);
        askedIds.remove(leaderId);
        if (askedIds.isEmpty()) {
            return new Map<Id, Contact>();
        }
        Map<Id, Contact> known = PW_GroupsGroupsSystem.contactsInLeaderScope(askedIds, leaderId, householdId);
        if (!known.keySet().containsAll(askedIds)) {
            throw PW_GroupsGroupsRules.notFound('A member Id is outside the leader\'s group and household');
        }
        return known;
    }

    /**
     * The group's members among the named people and their guardians; the leader's own rows come
     * with the group, which is never read whole (A46).
     * @param ledGroup the leader's group, with the leader's own member rows
     * @param known the named Contacts and the leader, by Id
     * @return the existing members the plan needs
     */
    public static List<PW_Group_Member__c> existingMembersFor(PW_Volunteer_Group__c ledGroup, Map<Id, Contact> known) {
        Set<Id> contactIds = new Set<Id>(known.keySet());
        for (Contact person : known.values()) {
            contactIds.add(person.PW_Guardian__c);
        }
        contactIds.remove(null);
        contactIds.remove(ledGroup.PW_Leader__c);
        List<PW_Group_Member__c> existing = new List<PW_Group_Member__c>(ledGroup.PW_Members__r);
        if (!contactIds.isEmpty()) {
            existing.addAll(PW_GroupsGroupsSystem.membersFor(ledGroup.Id, contactIds));
        }
        return existing;
    }

    /**
     * The answer for the leader's group: their own rows first, then the others by name, at most 200
     * in all, with the count of every member from the group's roll-up.
     * @param ledGroup the leader's group, with its member count and the leader's own member rows
     * @param removedCount how many members were taken out after the group was read
     * @return the answer
     */
    public static PW_MyGroupDto myGroup(PW_Volunteer_Group__c ledGroup, Integer removedCount) {
        List<PW_Group_Member__c> shown = new List<PW_Group_Member__c>(ledGroup.PW_Members__r);
        Integer room = MAX_SHOWN_MEMBERS - shown.size();
        if (room > 0) {
            shown.addAll(PW_GroupsGroupsSystem.otherMembers(ledGroup.Id, ledGroup.PW_Leader__c, room));
        }
        Integer counted = ledGroup.PW_Member_Count__c == null ? 0 : ledGroup.PW_Member_Count__c.intValue();
        PW_MyGroupDto answer = PW_GroupsGroupsViews.myGroup(
            ledGroup,
            shown,
            PW_GroupsGroupsSystem.contactsWithCurrentWaiver(PW_GroupsGroupsViews.contactIdsOf(shown))
        );
        answer.details.memberCount = Math.max(counted - removedCount, shown.size());
        // A52: the group's own nightly rollup covers every member, not only the 200 answered.
        answer.details.hoursThisYear = ledGroup.PW_Hours_This_Year__c == null ? 0 : ledGroup.PW_Hours_This_Year__c;
        return answer;
    }
}
