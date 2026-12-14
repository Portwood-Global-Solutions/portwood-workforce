/**
 * Handles the change events of Outgoing Provider Requests (A33): sends the rows that were just
 * saved, and the ones the hourly job touched to be sent again, 200 at a time. Each group goes to
 * `ProviderSlots.publishProviderRequests`, which sends the provider requests, and to
 * `ProviderSlots.publishOutboxEvents`, which publishes the Portwood events (A39); each takes only
 * its own Kind. The change-event trigger runs as the Automated Process user, who may publish
 * PW_Provider_Request__e and PW_Application_Submitted__e with no permission set; no person needs
 * Create on either.
 *
 * Created rows are sent; an updated row is sent only when its Send Attempts changed, so the update
 * that marks a request sent does not wake it again. A gap event names its rows without their
 * fields, so those rows are tried too; an overflow event names none, so every unsent row is swept.
 * Sending skips a row already sent, so a request is never sent twice. Once every row an event
 * names is sent, it sets a resume checkpoint, so a retry starts after the last event handled.
 * When the limits leave no room, it stops; the hourly retry wakes what is left.
 */
public inherited sharing class PW_ProviderOutboxChangeHandler extends PW_TriggerHandler {
    private static final Integer CHUNK_SIZE = 200;
    private static final Integer SWEEP_LIMIT = 2000;
    // Queries one send may use, so the handler stops before the governor limit and leaves the rest
    // for the hourly retry.
    private static final Integer QUERIES_PER_SEND = 7;
    private static final String ATTEMPTS_FIELD = 'PW_Attempts__c';
    private static final Set<String> NAMED_ROWS = new Set<String>{ 'CREATE', 'GAP_CREATE', 'GAP_UPDATE' };
    private static final String UPDATE_CHANGE = 'UPDATE';
    private static final String OVERFLOW = 'GAP_OVERFLOW';

    private List<Id> waiting = new List<Id>();
    private final Set<Id> seen = new Set<Id>();
    private Integer sentCount = 0;

    /**
     * Sends the requests the delivered change events name.
     * @param records the delivered `PW_Provider_Outbox__ChangeEvent` events
     */
    protected override void afterInsert(List<SObject> records) {
        handle((List<PW_Provider_Outbox__ChangeEvent>) records);
    }

    /**
     * Sends the requests the change events name, in groups of 200, with a checkpoint after each.
     * @param changes the change events, in delivery order
     * @return how many requests were sent
     */
    @TestVisible
    private Integer handle(List<PW_Provider_Outbox__ChangeEvent> changes) {
        for (PW_Provider_Outbox__ChangeEvent change : changes) {
            for (Id requestId : idsOf(change.ChangeEventHeader)) {
                if (seen.add(requestId)) {
                    waiting.add(requestId);
                }
            }
            if (!sendFullGroups()) {
                return sentCount;
            }
            if (waiting.isEmpty()) {
                checkpoint(change.ReplayId);
            }
        }
        if (sendRest() && !changes.isEmpty()) {
            checkpoint(changes[changes.size() - 1].ReplayId);
        }
        return sentCount;
    }

    private List<Id> idsOf(EventBus.ChangeEventHeader header) {
        String changeType = header.getChangeType();
        if (changeType == OVERFLOW) {
            return PW_ProviderSlotsRequestsSystem.unsentIds(SWEEP_LIMIT);
        }
        Boolean retried = changeType == UPDATE_CHANGE && header.getChangedFields().contains(ATTEMPTS_FIELD);
        if (NAMED_ROWS.contains(changeType) || retried) {
            return (List<Id>) header.getRecordIds();
        }
        return new List<Id>();
    }

    // Sends every full group of 200; false when the limits leave no room for another send.
    private Boolean sendFullGroups() {
        while (waiting.size() >= CHUNK_SIZE) {
            if (!send(CHUNK_SIZE)) {
                return false;
            }
        }
        return true;
    }

    private Boolean sendRest() {
        return waiting.isEmpty() || send(waiting.size());
    }

    private Boolean send(Integer count) {
        if (Limits.getQueries() + QUERIES_PER_SEND > Limits.getLimitQueries()) {
            return false;
        }
        List<Id> chunk = new List<Id>();
        List<Id> rest = new List<Id>();
        for (Integer i = 0; i < waiting.size(); i++) {
            if (i < count) {
                chunk.add(waiting[i]);
            } else {
                rest.add(waiting[i]);
            }
        }
        waiting = rest;
        sentCount += PW_ProviderSlotsServices.requests().publishProviderRequests(chunk);
        sentCount += PW_ProviderSlotsServices.outbox().publishOutboxEvents(chunk);
        return true;
    }

    private static void checkpoint(String replayId) {
        if (Trigger.isExecuting && String.isNotBlank(replayId)) {
            EventBus.TriggerContext.currentContext().setResumeCheckpoint(replayId);
        }
    }
}
