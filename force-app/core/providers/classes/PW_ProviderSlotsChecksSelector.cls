/**
 * Every query the Checks part of the ProviderSlots service runs: a person's earlier checks, the
 * checks a provider's results name, the checks a safety officer sees, and the safety officers to
 * tell. Every query runs in user mode with bind variables, so a coordinator or anyone else without
 * Background Check access reads nothing.
 */
public inherited sharing class PW_ProviderSlotsChecksSelector {
    /** The most checks one list returns. */
    public static final Integer MAX_ROWS = 2000;
    /** The permission set group whose members review background checks. */
    public static final String SAFETY_OFFICER_GROUP = 'PW_Safety_Officer';

    /**
     * Reads the checks already on file for some people, newest first, to find consent and open
     * requests.
     * @param contactIds the people
     * @return their checks the running user can see
     */
    public List<PW_Background_Check__c> selectByContactIds(Set<Id> contactIds) {
        return [
            SELECT Id, PW_Contact__c, PW_Status__c, PW_Request_Id__c, PW_Consent_Given_On__c, PW_Consent_Waiver__c
            FROM PW_Background_Check__c
            WHERE PW_Contact__c IN :contactIds
            WITH USER_MODE
            ORDER BY CreatedDate DESC, Id DESC
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * Reads the checks whose Request ID matches the Correlation IDs a provider sent back.
     * @param requestIds the Correlation IDs
     * @return the matching checks with the person's name
     */
    public List<PW_Background_Check__c> selectByRequestIds(Set<String> requestIds) {
        return [
            SELECT Id, PW_Contact__c, PW_Contact__r.Name, PW_Status__c, PW_Request_Id__c, PW_Completed_On__c
            FROM PW_Background_Check__c
            WHERE PW_Request_Id__c IN :requestIds
            WITH USER_MODE
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * Reads checks with the fields a safety officer sees, newest request first.
     * @param statuses the statuses to keep
     * @return the checks the running user can see
     */
    public List<PW_Background_Check__c> selectByStatuses(Set<String> statuses) {
        return [
            SELECT
                Id,
                PW_Contact__c,
                PW_Contact__r.Name,
                PW_Package_Name__c,
                PW_Status__c,
                PW_Provider__c,
                PW_Requested_On__c,
                PW_Completed_On__c,
                PW_Expires_On__c,
                PW_Notice_Sent_On__c
            FROM PW_Background_Check__c
            WHERE PW_Status__c IN :statuses
            WITH USER_MODE
            ORDER BY PW_Requested_On__c DESC NULLS LAST, Id DESC
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * Reads one check for review, with the fields a safety officer sees.
     * @param checkId the check
     * @return the check in a list, or an empty list when it is gone or hidden
     */
    public List<PW_Background_Check__c> selectForReview(Id checkId) {
        return [
            SELECT
                Id,
                PW_Contact__c,
                PW_Contact__r.Name,
                PW_Package_Name__c,
                PW_Status__c,
                PW_Provider__c,
                PW_Requested_On__c,
                PW_Completed_On__c,
                PW_Expires_On__c,
                PW_Notice_Sent_On__c,
                PW_Decision_Note__c
            FROM PW_Background_Check__c
            WHERE Id = :checkId
            WITH USER_MODE
            LIMIT 1
        ];
    }

    /**
     * Reads the active users who hold the Portwood Safety Officer group.
     * @return their user Ids
     */
    public Set<Id> selectSafetyOfficerIds() {
        Set<Id> userIds = new Set<Id>();
        for (PermissionSetAssignment assignment : [
            SELECT AssigneeId
            FROM PermissionSetAssignment
            WHERE PermissionSetGroup.DeveloperName = :SAFETY_OFFICER_GROUP AND Assignee.IsActive = TRUE
            WITH USER_MODE
            LIMIT :MAX_ROWS
        ]) {
            userIds.add(assignment.AssigneeId);
        }
        return userIds;
    }
}
