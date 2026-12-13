/**
 * Handles `PW_Error_Log_Event__e`: turns each published error event into a `PW_Error_Log__c`
 * record through `PW_ErrorLogSystem`.
 */
public inherited sharing class PW_ErrorLogEventTriggerHandler extends PW_TriggerHandler {
    /**
     * Writes the delivered events as error log records.
     * @param records the delivered `PW_Error_Log_Event__e` events
     */
    protected override void afterInsert(List<SObject> records) {
        PW_ErrorLogSystem.write((List<PW_Error_Log_Event__e>) records);
    }
}
