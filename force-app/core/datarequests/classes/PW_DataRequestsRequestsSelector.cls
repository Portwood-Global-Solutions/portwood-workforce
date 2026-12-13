/**
 * Every staff query for the Requests part of the DataRequests service: the data requests an admin
 * lists and decides, and the people staff may anonymize. Queries run in user mode with bind
 * variables, so staff read only what their access allows. Coordinators and admins have View All
 * on Data Requests, so they find the requests people made in the portal.
 */
public inherited sharing class PW_DataRequestsRequestsSelector {
    /** The most data requests one list reads. */
    @TestVisible
    private static final Integer MAX_ROWS = 2000;

    /**
     * Reads the data requests with any of the statuses, oldest first, with each person's name.
     * @param statuses the statuses
     * @return the requests the running user can see
     */
    public List<PW_Data_Request__c> requestsWithStatuses(Set<String> statuses) {
        return [
            SELECT
                Id,
                CreatedDate,
                PW_Contact__c,
                PW_Contact__r.Name,
                PW_Request_Type__c,
                PW_Status__c,
                PW_Notes__c,
                PW_Due_On__c,
                PW_Completed_On__c
            FROM PW_Data_Request__c
            WHERE PW_Status__c IN :statuses
            WITH USER_MODE
            ORDER BY CreatedDate, Id
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * Reads data requests by Id, for a decision.
     * @param requestIds the requests
     * @return the requests the running user can see
     */
    public List<PW_Data_Request__c> requestsByIds(Set<Id> requestIds) {
        return [
            SELECT Id, PW_Contact__c, PW_Request_Type__c, PW_Status__c, PW_Notes__c
            FROM PW_Data_Request__c
            WHERE Id IN :requestIds
            WITH USER_MODE
        ];
    }

    /**
     * Reads which of some people the running user can see, for anonymizing.
     * @param contactIds the people
     * @return the Contacts the running user can see, with only their Id
     */
    public List<Contact> visibleContacts(Set<Id> contactIds) {
        return [SELECT Id FROM Contact WHERE Id IN :contactIds WITH USER_MODE];
    }
}
