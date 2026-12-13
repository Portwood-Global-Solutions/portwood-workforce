/**
 * Writes `PW_Error_Log__c` records from delivered `PW_Error_Log_Event__e` events, and publishes
 * events for `PW_ErrorLog`, writing any the platform refuses straight to log records.
 *
 * Why system mode and without sharing: platform event triggers run as the Automated Process user,
 * which holds no Portwood permission sets, and an error log must be written whoever caused the
 * error, including the portal guest user, who may not publish the event at all (red team RT-05).
 * This class only copies event fields into new log records; it reads nothing and returns nothing
 * to a caller but counts.
 */
public without sharing class PW_ErrorLogSystem {
    /**
     * Inserts one error log record per event. Rows that fail to save are skipped so one bad event
     * never blocks the rest.
     * @param events the delivered events
     * @return the number of log records saved
     */
    public static Integer write(List<PW_Error_Log_Event__e> events) {
        if (events == null || events.isEmpty()) {
            return 0;
        }
        List<PW_Error_Log__c> logs = new List<PW_Error_Log__c>();
        Datetime now = Datetime.now();
        for (PW_Error_Log_Event__e event : events) {
            logs.add(
                new PW_Error_Log__c(
                    PW_Source__c = event.PW_Source__c,
                    PW_Message__c = event.PW_Message__c,
                    PW_Stack__c = event.PW_Stack__c,
                    PW_Context_Id__c = event.PW_Context_Id__c,
                    PW_Severity__c = event.PW_Severity__c,
                    PW_Occurred_At__c = event.CreatedDate == null ? now : event.CreatedDate
                )
            );
        }
        Integer saved = 0;
        for (Database.SaveResult result : Database.insert(logs, false, AccessLevel.SYSTEM_MODE)) {
            if (result.isSuccess()) {
                saved++;
            }
        }
        return saved;
    }

    /**
     * Publishes error events. Events the platform refuses (the guest user may not publish them;
     * the refusal comes back in the results, it is not thrown) are written straight to log
     * records in this transaction instead.
     * @param events the events
     * @return the number of events neither published nor written
     */
    public static Integer publishOrWrite(List<PW_Error_Log_Event__e> events) {
        List<PW_Error_Log_Event__e> refused = new List<PW_Error_Log_Event__e>();
        List<Database.SaveResult> results = EventBus.publish(events);
        for (Integer i = 0; i < results.size(); i++) {
            if (!results[i].isSuccess()) {
                refused.add(events[i]);
            }
        }
        return refused.isEmpty() ? 0 : writeRefused(refused);
    }

    /**
     * Writes events the platform refused to publish, when the transaction can still save.
     * @param events the refused events
     * @return the number of events that could not be written
     */
    @TestVisible
    private static Integer writeRefused(List<PW_Error_Log_Event__e> events) {
        Boolean canSave = Limits.getDmlStatements() < Limits.getLimitDmlStatements();
        return events.size() - (canSave ? write(events) : 0);
    }
}
