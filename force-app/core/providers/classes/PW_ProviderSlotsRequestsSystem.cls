/**
 * Saves Outgoing Provider Requests, sends them as signed Provider Request events, and wakes the
 * ones left unsent, for `PW_ProviderRequestOutbox`, `PW_ProviderSlotsRequestsService`, and
 * `PW_ProviderOutboxChangeHandler` (A32, A33, RT-21).
 *
 * Why system mode and without sharing: no permission set may create, edit, or delete an Outgoing
 * Provider Request, and no person may publish the event, so a request is saved by whichever
 * Portwood part needs one (often while a portal guest books a ticket) and sent by the outbox's
 * change-event trigger, which runs as the Automated Process user, who holds no Portwood
 * permission set. The hourly retry runs as whoever scheduled the job and only adds to Send
 * Attempts, so their change events fire again. Saving writes only the rows the outbox helper built. Sending reads only the
 * requests it is given that are still unsent, publishes each once with its signature, sets Sent On,
 * and marks the record it is about sent, and only when that record still carries the request's
 * Correlation ID as its Request ID and is still waiting for it.
 */
public without sharing class PW_ProviderSlotsRequestsSystem {
    private static final PW_ProviderSlotsRequestsSelector SELECTOR = new PW_ProviderSlotsRequestsSelector();
    private static final String PENDING = 'Pending';
    private static final String REQUESTED = 'Requested';
    private static final String SENT = 'Sent';
    /** The Send Attempt at which a request still unsent is logged, once. */
    public static final Integer LOG_AT_ATTEMPT = 5;
    // Send Attempts is Number(3,0); it stays at its largest value after that.
    private static final Integer MAX_ATTEMPTS = 999;
    private static final Integer RETRY_LIMIT = 2000;
    private static final String LOG_SOURCE = 'PW_ProviderSlotsRequestsSystem';
    /** The events the last call published, so tests can check them; no subscriber reads this. */
    @TestVisible
    private static List<PW_Provider_Request__e> lastPublished = new List<PW_Provider_Request__e>();

    /**
     * Saves new Outgoing Provider Requests.
     * @param requests the requests, not yet saved
     */
    public static void save(List<PW_Provider_Outbox__c> requests) {
        if (!requests.isEmpty()) {
            Database.insert(requests, AccessLevel.SYSTEM_MODE);
        }
    }

    /**
     * Publishes the given requests that are still unsent, each as one signed event, sets their Sent
     * On, and marks the records they are about sent. A request whose event is refused stays unsent
     * for the next run.
     * @param requestIds at most 200 requests
     * @return how many were sent
     */
    public static Integer publish(List<Id> requestIds) {
        List<PW_Provider_Outbox__c> unsent = SELECTOR.selectUnsentForUpdate(new Set<Id>(requestIds));
        if (unsent.isEmpty()) {
            return 0;
        }
        List<PW_Provider_Request__e> events = new List<PW_Provider_Request__e>();
        for (PW_Provider_Outbox__c request : unsent) {
            events.add(PW_ProviderRequestSigner.sign(toEvent(request)));
        }
        List<Database.SaveResult> published = EventBus.publish(events);
        lastPublished = events;
        Datetime now = Datetime.now();
        List<PW_Provider_Outbox__c> sent = new List<PW_Provider_Outbox__c>();
        for (Integer i = 0; i < unsent.size(); i++) {
            if (published[i].isSuccess()) {
                sent.add(new PW_Provider_Outbox__c(Id = unsent[i].Id, PW_Sent_On__c = now));
            }
        }
        if (sent.isEmpty()) {
            return 0;
        }
        Database.update(sent, AccessLevel.SYSTEM_MODE);
        List<SObject> marked = new Marker(unsent, published, now).marked();
        if (!marked.isEmpty()) {
            Database.update(marked, AccessLevel.SYSTEM_MODE);
        }
        return sent.size();
    }

    /**
     * The unsent requests, oldest first, for a change event that names no rows.
     * @param max the most to answer
     * @return their Ids
     */
    public static List<Id> unsentIds(Integer max) {
        return new List<Id>(new Map<Id, PW_Provider_Outbox__c>(SELECTOR.selectUnsent(max)).keySet());
    }

    /**
     * Adds 1 to Send Attempts on requests still unsent that were saved before a time, so their
     * change event fires again and the trigger sends them. It keeps trying every hour until a
     * request is sent (A34), so requests saved before Change Data Capture was turned on go out
     * once it is. The requests reaching their fifth attempt are logged in one entry, once. Never
     * publishes.
     * @param savedBefore only requests saved before this time
     * @return how many requests were touched
     */
    public static Integer retry(Datetime savedBefore) {
        List<PW_Provider_Outbox__c> touched = new List<PW_Provider_Outbox__c>();
        Integer reachedLogAttempt = 0;
        for (PW_Provider_Outbox__c request : SELECTOR.selectUnsentSavedBefore(savedBefore, RETRY_LIMIT)) {
            Integer attempts = Math.min((request.PW_Attempts__c ?? 0).intValue() + 1, MAX_ATTEMPTS);
            if (attempts == LOG_AT_ATTEMPT) {
                reachedLogAttempt++;
            }
            touched.add(new PW_Provider_Outbox__c(Id = request.Id, PW_Attempts__c = attempts));
        }
        if (!touched.isEmpty()) {
            Database.update(touched, AccessLevel.SYSTEM_MODE);
        }
        if (reachedLogAttempt > 0) {
            PW_ErrorLog.log(
                LOG_SOURCE,
                reachedLogAttempt +
                    ' provider requests were not sent after ' +
                    LOG_AT_ATTEMPT +
                    ' tries. Check that Change Data Capture is on for Outgoing Provider Requests.',
                PW_ErrorLog.SEVERITY_WARNING
            );
        }
        return touched.size();
    }

    private static PW_Provider_Request__e toEvent(PW_Provider_Outbox__c request) {
        return new PW_Provider_Request__e(
            PW_Slot__c = request.PW_Slot__c,
            PW_Adapter_Name__c = request.PW_Adapter_Name__c,
            PW_Action__c = request.PW_Action__c,
            PW_Record_Id__c = request.PW_Record_Id__c,
            PW_Correlation_Id__c = request.PW_Correlation_Id__c,
            PW_Payload_Json__c = request.PW_Payload_Json__c
        );
    }

    /**
     * Marks the records that sent requests are about: a Payment gets Request Sent On, a Background
     * Check Status Requested and Requested On, a Payout Status Sent.
     */
    private class Marker {
        private final Map<Id, String> correlationByRecord = new Map<Id, String>();
        private final Datetime now;

        Marker(List<PW_Provider_Outbox__c> requests, List<Database.SaveResult> published, Datetime now) {
            this.now = now;
            for (Integer i = 0; i < requests.size(); i++) {
                Id recordId = recordIdOf(requests[i]);
                if (published[i].isSuccess() && recordId != null) {
                    correlationByRecord.put(recordId, requests[i].PW_Correlation_Id__c);
                }
            }
        }

        List<SObject> marked() {
            List<SObject> rows = new List<SObject>();
            rows.addAll(payments());
            rows.addAll(checks());
            rows.addAll(payouts());
            return rows;
        }

        private List<SObject> payments() {
            List<SObject> rows = new List<SObject>();
            Set<Id> ids = idsOf(PW_Payment__c.SObjectType);
            for (PW_Payment__c payment : SELECTOR.selectPayments(ids)) {
                if (matches(payment.Id, payment.PW_Request_Id__c) && payment.PW_Status__c == PENDING) {
                    rows.add(new PW_Payment__c(Id = payment.Id, PW_Request_Sent_On__c = now));
                }
            }
            return rows;
        }

        private List<SObject> checks() {
            List<SObject> rows = new List<SObject>();
            Set<Id> ids = idsOf(PW_Background_Check__c.SObjectType);
            for (PW_Background_Check__c check : SELECTOR.selectChecks(ids)) {
                Boolean waiting = check.PW_Status__c == REQUESTED && check.PW_Requested_On__c == null;
                if (waiting && matches(check.Id, check.PW_Request_Id__c)) {
                    rows.add(
                        new PW_Background_Check__c(Id = check.Id, PW_Status__c = REQUESTED, PW_Requested_On__c = now)
                    );
                }
            }
            return rows;
        }

        private List<SObject> payouts() {
            List<SObject> rows = new List<SObject>();
            Set<Id> ids = idsOf(PW_Payout__c.SObjectType);
            for (PW_Payout__c payout : SELECTOR.selectPayouts(ids)) {
                if (matches(payout.Id, payout.PW_Request_Id__c) && payout.PW_Status__c == PENDING) {
                    rows.add(new PW_Payout__c(Id = payout.Id, PW_Status__c = SENT));
                }
            }
            return rows;
        }

        private Set<Id> idsOf(SObjectType type) {
            Set<Id> ids = new Set<Id>();
            for (Id recordId : correlationByRecord.keySet()) {
                if (recordId.getSObjectType() == type) {
                    ids.add(recordId);
                }
            }
            return ids;
        }

        private Boolean matches(Id recordId, String requestId) {
            return String.isNotBlank(requestId) && requestId == correlationByRecord.get(recordId);
        }
    }

    private static Id recordIdOf(PW_Provider_Outbox__c request) {
        try {
            return String.isBlank(request.PW_Record_Id__c) ? null : Id.valueOf(request.PW_Record_Id__c);
        } catch (StringException notAnId) {
            return null;
        }
    }
}
