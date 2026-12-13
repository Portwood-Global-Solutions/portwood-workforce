/**
 * Subscribes to `PW_Error_Log_Event__e` and writes each event to a `PW_Error_Log__c` record.
 */
trigger PW_ErrorLogEventTrigger on PW_Error_Log_Event__e(after insert) {
    new PW_ErrorLogEventTriggerHandler().run();
}
