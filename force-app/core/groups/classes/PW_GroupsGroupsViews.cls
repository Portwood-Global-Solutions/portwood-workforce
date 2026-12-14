/**
 * Turns Volunteer Groups and Group Members into the Groups part's answers (GroupView, MyGroup, and
 * GroupMemberView in score/contracts/groups.yaml). Only the fields the contract names leave here.
 */
public inherited sharing class PW_GroupsGroupsViews {
    /**
     * The group a leader leads, with the members the answer shows (A46: at most 200, the leader
     * first, then by name). The caller sets details.memberCount to the count of all its members.
     * @param ledGroup the group, with its leader's name
     * @param shown the members to list, with their Contacts
     * @param withWaiver the Contacts with a current waiver
     * @return the answer
     */
    public static PW_MyGroupDto myGroup(
        PW_Volunteer_Group__c ledGroup,
        List<PW_Group_Member__c> shown,
        Set<Id> withWaiver
    ) {
        PW_MyGroupDto answer = new PW_MyGroupDto();
        answer.details = groupView(ledGroup, shown);
        answer.members = new List<PW_GroupMemberViewDto>();
        for (PW_Group_Member__c member : shown) {
            answer.members.add(memberView(member, withWaiver));
        }
        return answer;
    }

    /**
     * The Contacts of some Group Members.
     * @param members the Group Members
     * @return their Contact Ids
     */
    public static Set<Id> contactIdsOf(List<PW_Group_Member__c> members) {
        Set<Id> contactIds = new Set<Id>();
        for (PW_Group_Member__c member : members) {
            contactIds.add(member.PW_Contact__c);
        }
        return contactIds;
    }

    /**
     * A group at a glance. Hours this year add up the members' Hours This Year.
     * @param record the group, with its leader's name
     * @param members its members, with their Contacts
     * @return the answer
     */
    public static PW_GroupViewDto groupView(PW_Volunteer_Group__c record, List<PW_Group_Member__c> members) {
        PW_GroupViewDto view = new PW_GroupViewDto();
        view.groupId = record.Id;
        view.name = record.Name;
        view.kind = record.PW_Group_Type__c;
        view.leaderName = record.PW_Leader__r?.Name;
        view.accountId = record.PW_Account__c;
        view.memberCount = members.size();
        view.hoursThisYear = 0;
        for (PW_Group_Member__c member : members) {
            Decimal hours = member.PW_Contact__r?.PW_Hours_This_Year__c;
            view.hoursThisYear += hours == null ? 0 : hours;
        }
        return view;
    }

    /**
     * One member, with whether they are a minor and their waiver is current.
     * @param member the Group Member, with its Contact
     * @param withWaiver the Contacts with a current waiver
     * @return the answer
     */
    public static PW_GroupMemberViewDto memberView(PW_Group_Member__c member, Set<Id> withWaiver) {
        Contact person = member.PW_Contact__r;
        PW_GroupMemberViewDto view = new PW_GroupMemberViewDto();
        view.memberId = member.Id;
        view.contactId = person.Id;
        view.name = String.isNotBlank(person.Name)
            ? person.Name
            : String.join(new List<String>{ person.FirstName, person.LastName }, ' ').trim();
        view.role = member.PW_Member_Type__c;
        view.minor = view.role == PW_GroupsGroupsRules.ROLE_MINOR || PW_GroupsGroupsRules.isMinor(person.Birthdate);
        view.waiverCurrent = withWaiver.contains(person.Id);
        return view;
    }
}
