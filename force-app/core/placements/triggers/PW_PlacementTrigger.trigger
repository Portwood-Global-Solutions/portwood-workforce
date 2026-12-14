/**
 * Shares each Placement with its Staff Supervisor (PLC-006). Logic lives in PW_PlacementTriggerHandler.
 */
trigger PW_PlacementTrigger on PW_Placement__c(after insert, after update, after undelete) {
    new PW_PlacementTriggerHandler().run();
}
