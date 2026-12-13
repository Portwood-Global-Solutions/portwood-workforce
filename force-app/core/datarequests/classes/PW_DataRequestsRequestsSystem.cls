/**
 * The system paths of the Requests part of the DataRequests service: a signed-in volunteer filing
 * a data request from the portal (DataRequests.requestMyDataAction), and saving the decisions
 * staff make (DataRequests.decideDataRequests).
 *
 * Why without sharing and system mode:
 * - fileRequest: the portal calls it as the site guest user, who has no object or field access by
 *   design. PW_GuestDataRequestsResource resolves the session and PW_DataRequestsRequestsService
 *   checks its self scope before calling here with only that session's Contact. The request is
 *   always filed for that Contact, never for an Id from the client, and the one query reads only
 *   that Contact's email and their open requests of the same kind.
 * - saveDecisions: Data Requests are never shared (A23), and a coordinator does not own the
 *   requests made in the portal and has no Modify All. PW_DataRequestsDecisions first checks that
 *   the caller may edit Data Requests (a describe check) and reads the requests in user mode, so
 *   only requests the caller can see, decided by a caller who may edit them, are saved here.
 */
public without sharing class PW_DataRequestsRequestsSystem {
    /** Days a person waits at most for an answer. */
    public static final Integer DAYS_TO_ANSWER = 30;
    private static final String RECEIVED = 'Received';

    /**
     * Files a data request for the signed-in person: Received today, due in 30 days, from the
     * person's own email. One open request of each kind at a time.
     * @param contactId the signed-in person, from the resolved identity
     * @param kind Copy of My Data, Correct My Data, or Delete My Data
     * @param details what the person asked to have fixed, or null
     * @return the saved request
     */
    public static PW_Data_Request__c fileRequest(Id contactId, String kind, String details) {
        Set<String> closed = PW_DataRequestsRequestsService.CLOSED_STATUSES;
        List<Contact> people = [
            SELECT
                Email,
                (
                    SELECT Id
                    FROM PW_Data_Requests__r
                    WHERE PW_Request_Type__c = :kind AND PW_Status__c NOT IN :closed
                    LIMIT 1
                )
            FROM Contact
            WHERE Id = :contactId
            WITH SYSTEM_MODE
        ];
        if (people.isEmpty()) {
            throw PW_Exception.notAuthorized('The signed-in person is gone');
        }
        if (!people[0].PW_Data_Requests__r.isEmpty()) {
            throw PW_Exception.validation(
                PW_DataRequestsRequestsService.LABEL_ALREADY_REQUESTED,
                'An open request of this kind exists'
            );
        }
        PW_Data_Request__c request = new PW_Data_Request__c(
            PW_Contact__c = contactId,
            PW_Request_Type__c = kind,
            PW_Status__c = RECEIVED,
            PW_Requester_Email__c = people[0].Email,
            PW_Received_On__c = Date.today(),
            PW_Due_On__c = Date.today().addDays(DAYS_TO_ANSWER),
            PW_Notes__c = details
        );
        Database.insert(request, AccessLevel.SYSTEM_MODE);
        return request;
    }

    /**
     * Saves decided data requests. Each saves or fails on its own.
     * @param decided the requests with their new status, dates, handler, and notes
     * @return one save result per request, in the order given
     */
    public static List<Database.SaveResult> saveDecisions(List<PW_Data_Request__c> decided) {
        return Database.update(decided, false, AccessLevel.SYSTEM_MODE);
    }
}
