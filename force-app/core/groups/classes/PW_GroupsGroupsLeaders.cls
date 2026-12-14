/**
 * Who is a saved group's Leader member (GRP-018, A46): staff name a group's leader through
 * saveGroup, and the leader's Group Member gets Member Type Leader while whoever led before becomes a
 * Member. It reads and writes nothing itself.
 */
public inherited sharing class PW_GroupsGroupsLeaders {
    /**
     * The Group Members a saved group's leader needs, to save in one upsert: none when the group has
     * no leader (A22). The leader gets Member Type Leader, as a new member who joins today or by
     * changing the member they already are (A46), and anyone else who was the Leader becomes a Member.
     * @param groupId the saved group
     * @param leaderContactId the group's leader, or null
     * @param existing the group's members before the save
     * @return the Group Members to insert or update
     */
    public static List<PW_Group_Member__c> leaderChanges(
        Id groupId,
        Id leaderContactId,
        List<PW_Group_Member__c> existing
    ) {
        List<PW_Group_Member__c> changes = new List<PW_Group_Member__c>();
        if (leaderContactId == null) {
            return changes;
        }
        Boolean leaderIsMember = false;
        for (PW_Group_Member__c member : existing) {
            Boolean isLeader = member.PW_Contact__c == leaderContactId;
            leaderIsMember |= isLeader;
            String role = isLeader ? PW_GroupsGroupsRules.ROLE_LEADER : demoted(member.PW_Member_Type__c);
            if (role != member.PW_Member_Type__c) {
                changes.add(new PW_Group_Member__c(Id = member.Id, PW_Member_Type__c = role));
            }
        }
        if (!leaderIsMember) {
            changes.add(
                new PW_Group_Member__c(
                    PW_Volunteer_Group__c = groupId,
                    PW_Contact__c = leaderContactId,
                    PW_Member_Type__c = PW_GroupsGroupsRules.ROLE_LEADER,
                    PW_Joined_On__c = Date.today()
                )
            );
        }
        return changes;
    }

    private static String demoted(String role) {
        return role == PW_GroupsGroupsRules.ROLE_LEADER ? PW_GroupsGroupsRules.ROLE_MEMBER : role;
    }
}
