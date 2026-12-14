/**
 * The Outbox part of ProviderSlots (A39, RT-21): publishes the Portwood events saved to the
 * outbox. PW_ProviderOutboxChangeHandler calls it from the outbox's change-event trigger, which
 * runs as the Automated Process user, who may publish with no permission set.
 */
public with sharing class PW_ProviderSlotsOutboxService implements PW_IProviderSlotsOutboxService {
    /** The most rows one call takes. */
    public static final Integer MAX_ITEMS = 200;
    private static final String LABEL_TOO_MANY = 'PW_Error_Too_Many';

    /**
     * Publishes one PW_Application_Submitted__e per given row with Kind Application Submitted that
     * is still unsent, and sets its Sent On. Sent rows and Provider Request rows are skipped; a
     * refused publish leaves its row unsent for the hourly retry and is logged once.
     * @param requestIds at most 200 Outgoing Provider Requests
     * @return how many events were published
     */
    public Integer publishOutboxEvents(List<Id> requestIds) {
        if (requestIds == null || requestIds.isEmpty()) {
            return 0;
        }
        if (requestIds.size() > MAX_ITEMS) {
            throw PW_Exception.validation(LABEL_TOO_MANY, 'Refused: more than ' + MAX_ITEMS + ' rows');
        }
        return PW_ProviderSlotsOutboxSystem.publish(requestIds);
    }
}
