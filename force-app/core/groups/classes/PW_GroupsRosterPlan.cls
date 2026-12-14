/**
 * Decides, group by group, who leaves and who stays when staff take members out of groups (A36), for
 * PW_GroupsRosterService. Minors leave first, then adults leave in the order asked while an adult
 * would still be left for any minor who stays. A minor is a Minor member or someone younger than Age
 * Needing a Guardian.
 */
public inherited sharing class PW_GroupsRosterPlan {
    private final List<Id> askedOrder;
    private final Set<Id> askedIds;
    /** The asked members the user can see. */
    public final Set<Id> found = new Set<Id>();
    /** The members to delete. */
    public final List<PW_Group_Member__c> leaving = new List<PW_Group_Member__c>();
    /** The members kept back, with the label key that says why. */
    public final Map<Id, String> refusals = new Map<Id, String>();
    /** The leaving members who are their group's Leader, with that group's Id. */
    public final Map<Id, Id> leaderMembers = new Map<Id, Id>();

    /**
     * Starts a plan for the members asked for.
     * @param askedIds the Group Member Ids to take out, in the order asked
     */
    public PW_GroupsRosterPlan(List<Id> askedIds) {
        this.askedOrder = new List<Id>(new Set<Id>(askedIds));
        this.askedIds = new Set<Id>(askedIds);
    }

    /**
     * Decides each group's members.
     * @param groups the groups holding the asked members, each with every member the user can see
     */
    public void decide(List<PW_Volunteer_Group__c> groups) {
        for (PW_Volunteer_Group__c record : groups) {
            decideGroup(record);
        }
    }

    private void decideGroup(PW_Volunteer_Group__c record) {
        Map<Id, PW_Group_Member__c> askedAdults = new Map<Id, PW_Group_Member__c>();
        Integer adultsLeft = 0;
        Integer minorsLeft = 0;
        for (PW_Group_Member__c member : record.PW_Members__r) {
            Boolean isAsked = askedIds.contains(member.Id);
            if (isAsked) {
                found.add(member.Id);
            }
            if (!isMinor(member)) {
                adultsLeft++;
            } else if (isAsked) {
                leave(record, member);
            } else {
                minorsLeft++;
            }
            if (isAsked && !isMinor(member)) {
                askedAdults.put(member.Id, member);
            }
        }
        // With no minor staying, every asked adult may leave.
        Integer adultsForMinors = minorsLeft > 0 ? adultsLeft : askedAdults.size() + 1;
        decideAdults(record, inAskedOrder(askedAdults), adultsForMinors);
    }

    /**
     * Adults leave in the order asked until one would be left alone with the minors.
     * @param record the group
     * @param askedAdults the adults asked to leave, in the order asked
     * @param adultsInGroup the adults in the group, or more than asked when no minor stays
     */
    private void decideAdults(
        PW_Volunteer_Group__c record,
        List<PW_Group_Member__c> askedAdults,
        Integer adultsInGroup
    ) {
        Integer adultsLeft = adultsInGroup;
        for (PW_Group_Member__c adult : askedAdults) {
            if (adultsLeft == 1) {
                refusals.put(adult.Id, PW_GroupsRosterService.LABEL_NEEDS_GUARDIAN);
            } else {
                adultsLeft--;
                leave(record, adult);
            }
        }
    }

    private List<PW_Group_Member__c> inAskedOrder(Map<Id, PW_Group_Member__c> members) {
        if (members.size() < 2) {
            return members.values();
        }
        List<PW_Group_Member__c> ordered = new List<PW_Group_Member__c>();
        for (Id memberId : askedOrder) {
            if (members.containsKey(memberId)) {
                ordered.add(members.get(memberId));
            }
        }
        return ordered;
    }

    private void leave(PW_Volunteer_Group__c record, PW_Group_Member__c member) {
        leaving.add(member);
        if (record.PW_Leader__c != null && member.PW_Contact__c == record.PW_Leader__c) {
            leaderMembers.put(member.Id, record.Id);
        }
    }

    private static Boolean isMinor(PW_Group_Member__c member) {
        return member.PW_Member_Type__c == PW_GroupsGroupsRules.ROLE_MINOR ||
            PW_GroupsGroupsRules.isMinor(member.PW_Contact__r?.Birthdate);
    }
}
