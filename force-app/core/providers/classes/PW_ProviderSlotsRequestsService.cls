/**
 * The Requests part of the ProviderSlots service (A22, A32, A33, RT-21): sends saved Outgoing
 * Provider Requests as signed Provider Request events. PW_ProviderOutboxChangeHandler calls it from
 * the outbox's change-event trigger, as the Automated Process user. The hourly PW_ProviderRequestJob
 * calls retryProviderRequests, which never publishes: it wakes unsent requests so their change
 * event fires again. The work runs in PW_ProviderSlotsRequestsSystem.
 */
public with sharing class PW_ProviderSlotsRequestsService implements PW_IProviderSlotsRequestsService {
    /** The most requests one call takes. */
    public static final Integer MAX_ITEMS = 200;
    /** The shortest wait before a request is tried again, in minutes. */
    public static final Integer MIN_RETRY_MINUTES = 15;
    /** The longest wait before a request is tried again, in minutes. */
    public static final Integer MAX_RETRY_MINUTES = 1440;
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

    /**
     * Adds 1 to Send Attempts on requests still unsent after the wait, so their change event fires
     * again and the trigger sends them. Never publishes. It keeps trying every hour until a request
     * is sent; the fifth attempt is logged once.
     * @param olderThanMinutes the wait, from 15 to 1440 minutes; kept within that range
     * @return how many requests were touched
     */
    public Integer retryProviderRequests(Integer olderThanMinutes) {
        Integer wait = Math.min(Math.max(olderThanMinutes ?? MIN_RETRY_MINUTES, MIN_RETRY_MINUTES), MAX_RETRY_MINUTES);
        return PW_ProviderSlotsRequestsSystem.retry(Datetime.now().addMinutes(-wait));
    }
}
