/**
 * Writes `PW_Error_Log__c` records from delivered `PW_Error_Log_Event__e` events.
 *
 * Why system mode and without sharing: platform event triggers run as the Automated Process user,
 * which holds no Portwood permission sets, and an error log must be written whoever caused the
 * error (including the portal guest user). This class only copies event fields into new log
 * records; it reads nothing and returns nothing to a caller.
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
}
