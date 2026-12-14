/**
 * Staff queries for taking members out of groups (A36). Every query runs in user mode with bind
 * variables, so object, field, and sharing access are those of the running user.
 */
public inherited sharing class PW_GroupsRosterSelector {
    /**
     * Reads the groups that hold any of the given members, each with every member the user can see,
     * in one query.
     * @param memberIds the Group Member Ids asked for
     * @return the groups, each with its Group Member records and their Contacts' birthdates
     */
    public List<PW_Volunteer_Group__c> groupsHoldingMembers(Set<Id> memberIds) {
        return [
            SELECT
                Id,
                PW_Leader__c,
                (
                    SELECT Id, PW_Contact__c, PW_Member_Type__c, PW_Contact__r.Birthdate
                    FROM PW_Members__r
                    ORDER BY CreatedDate ASC, Id ASC
                )
            FROM PW_Volunteer_Group__c
            WHERE Id IN (SELECT PW_Volunteer_Group__c FROM PW_Group_Member__c WHERE Id IN :memberIds)
            WITH USER_MODE
        ];
    }
}
