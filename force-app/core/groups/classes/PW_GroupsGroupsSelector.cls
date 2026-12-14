/**
 * Staff queries for groups and households: Volunteer Groups with their members, the Contacts staff
 * add to them, and whether each Contact's waiver is current. Every query runs in user mode with
 * bind variables, so object, field, and sharing access are those of the running user.
 */
public inherited sharing class PW_GroupsGroupsSelector {
    private static final String WAIVER_VALID = 'Valid';

    /**
     * Reads groups with their members, as the running user sees them.
     * @param groupIds the group Ids
     * @return the groups, each with its Group Member records
     */
    public List<PW_Volunteer_Group__c> groupsWithMembers(Set<Id> groupIds) {
        return [
            SELECT
                Id,
                Name,
                PW_Group_Type__c,
                PW_Leader__c,
                PW_Leader__r.Name,
                PW_Account__c,
                PW_Active__c,
                (
                    SELECT
                        Id,
                        PW_Contact__c,
                        PW_Member_Type__c,
                        PW_Contact__r.Name,
                        PW_Contact__r.Birthdate,
                        PW_Contact__r.PW_Guardian__c,
                        PW_Contact__r.PW_Hours_This_Year__c
                    FROM PW_Members__r
                    ORDER BY CreatedDate ASC, Id ASC
                )
            FROM PW_Volunteer_Group__c
            WHERE Id IN :groupIds
            WITH USER_MODE
        ];
    }

    /**
     * Reads the Contacts staff name as leaders or members.
     * @param contactIds the Contact Ids
     * @return the Contacts the running user can see, by Id
     */
    public Map<Id, Contact> contactsById(Set<Id> contactIds) {
        return new Map<Id, Contact>(
            [
                SELECT Id, Name, FirstName, LastName, Birthdate, PW_Guardian__c, PW_Hours_This_Year__c
                FROM Contact
                WHERE Id IN :contactIds
                WITH USER_MODE
            ]
        );
    }

    /**
     * Finds the Contacts with a current waiver: a Valid Waiver Signature that has not expired. A user
     * who cannot read Waiver Signatures sees none as current.
     * @param contactIds the Contact Ids
     * @return the Contacts among them with a current waiver
     */
    public Set<Id> contactsWithCurrentWaiver(Set<Id> contactIds) {
        Set<Id> current = new Set<Id>();
        if (contactIds.isEmpty() || !Schema.SObjectType.PW_Waiver_Acceptance__c.isAccessible()) {
            return current;
        }
        Date today = Date.today();
        for (PW_Waiver_Acceptance__c waiver : [
            SELECT PW_Contact__c
            FROM PW_Waiver_Acceptance__c
            WHERE
                PW_Contact__c IN :contactIds
                AND PW_Status__c = :WAIVER_VALID
                AND (PW_Expires_On__c = NULL
                OR PW_Expires_On__c >= :today)
            WITH USER_MODE
        ]) {
            current.add(waiver.PW_Contact__c);
        }
        return current;
    }
}
