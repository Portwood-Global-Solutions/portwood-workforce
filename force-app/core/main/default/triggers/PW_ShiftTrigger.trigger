/**
 * Gives every new shift a check-in code, however it is made. Logic lives in PW_ShiftTriggerHandler.
 */
trigger PW_ShiftTrigger on PW_Shift__c(before insert) {
    new PW_ShiftTriggerHandler().run();
}
