/**
 * The Requests part of the ProviderSlots service (A22, A32, RT-21): sends saved Outgoing Provider
 * Requests as signed Provider Request events. The packaged flow PW_Provider_Request_Publish calls it
 * through PW_PublishProviderRequestsAction as the Automated Process user, and the hourly
 * PW_ProviderRequestJob calls it for any request the flow missed. The work runs in
 * PW_ProviderSlotsRequestsSystem.
 */
public with sharing class PW_ProviderSlotsRequestsService implements PW_IProviderSlotsRequestsService {
    /** The most requests one call takes. */
    public static final Integer MAX_ITEMS = 200;
    private static final String LABEL_TOO_MANY = 'PW_Error_Too_Many';

    /**
     * Publishes the given requests that are still unsent, signed, and marks them and the records
     * they are about sent. A request already sent is skipped.
     * @param requestIds at most 200 requests
     * @return how many were sent
     */
    public Integer publishProviderRequests(List<Id> requestIds) {
        if (requestIds == null || requestIds.isEmpty()) {
            return 0;
        }
        if (requestIds.size() > MAX_ITEMS) {
            throw PW_Exception.validation(LABEL_TOO_MANY, 'Refused: more than ' + MAX_ITEMS + ' requests');
        }
        return PW_ProviderSlotsRequestsSystem.publish(requestIds);
    }
}
