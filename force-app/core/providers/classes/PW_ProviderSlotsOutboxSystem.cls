/**
 * Publishes the Portwood events saved to the outbox by `PW_OutboxEvents` (A39, RT-21), for
 * `PW_ProviderSlotsOutboxService`.
 *
 * Why system mode and without sharing: it runs in the outbox's change-event trigger as the
 * Automated Process user, who holds no Portwood permission set, and no person may read, edit, or
 * publish these rows' events. It reads only the given rows with Kind Application Submitted that are
 * still unsent, publishes each once, and sets only their Sent On.
 */
public without sharing class PW_ProviderSlotsOutboxSystem {
    private static final PW_ProviderSlotsRequestsSelector SELECTOR = new PW_ProviderSlotsRequestsSelector();
    private static final String LOG_SOURCE = 'PW_ProviderSlotsOutboxSystem';
    /** The events the last call published, so tests can check them; no subscriber reads this. */
    @TestVisible
    private static List<PW_Application_Submitted__e> lastPublished = new List<PW_Application_Submitted__e>();

    /**
     * Publishes the given unsent Application Submitted rows and sets their Sent On. A refused event
     * leaves its row unsent; the refusals of one call are logged in one entry.
     * @param requestIds at most 200 rows
     * @return how many were published
     */
    public static Integer publish(List<Id> requestIds) {
        List<PW_Provider_Outbox__c> unsent = SELECTOR.selectUnsentEventsForUpdate(new Set<Id>(requestIds));
        if (unsent.isEmpty()) {
            return 0;
        }
        List<PW_Application_Submitted__e> events = new List<PW_Application_Submitted__e>();
        for (PW_Provider_Outbox__c row : unsent) {
            events.add(toEvent(row));
        }
        List<Database.SaveResult> published = EventBus.publish(events);
        lastPublished = events;
        Datetime now = Datetime.now();
        List<PW_Provider_Outbox__c> sent = new List<PW_Provider_Outbox__c>();
        List<String> refused = new List<String>();
        for (Integer i = 0; i < unsent.size(); i++) {
            if (published[i].isSuccess()) {
                sent.add(new PW_Provider_Outbox__c(Id = unsent[i].Id, PW_Sent_On__c = now));
            } else {
                refused.add(unsent[i].Id + ': ' + published[i].getErrors()[0].getMessage());
            }
        }
        if (!sent.isEmpty()) {
            Database.update(sent, AccessLevel.SYSTEM_MODE);
        }
        if (!refused.isEmpty()) {
            PW_ErrorLog.log(
                LOG_SOURCE,
                refused.size() +
                    ' Portwood events were refused and wait for the hourly retry. ' +
                    String.join(refused, '; '),
                PW_ErrorLog.SEVERITY_ERROR
            );
        }
        return sent.size();
    }

    private static PW_Application_Submitted__e toEvent(PW_Provider_Outbox__c row) {
        Map<String, Object> details = new Map<String, Object>();
        try {
            details = (Map<String, Object>) JSON.deserializeUntyped(row.PW_Payload_Json__c ?? '{}');
        } catch (Exception notAnObject) {
            details = new Map<String, Object>();
        }
        return new PW_Application_Submitted__e(
            PW_Record_Id__c = row.PW_Record_Id__c,
            PW_Contact_Id__c = (String) details.get(PW_OutboxEvents.PERSON_ID),
            PW_Intake_Form_Id__c = (String) details.get(PW_OutboxEvents.FORM_ID)
        );
    }
}
