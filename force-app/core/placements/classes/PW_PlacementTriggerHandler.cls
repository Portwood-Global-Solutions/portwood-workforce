/**
 * Handles `PW_Placement__c` (PLC-006, A43): after insert, after undelete, and after update when Staff
 * Supervisor changes, PW_PlacementSharingSystem gives the supervisor Read and takes it from the one
 * before. An owner change needs nothing: shares with an Apex sharing reason survive it.
 */
public inherited sharing class PW_PlacementTriggerHandler extends PW_TriggerHandler {
    /**
     * Shares new Placements with their supervisors.
     * @param records Trigger.new
     */
    protected override void afterInsert(List<SObject> records) {
        PW_PlacementSharingSystem.shareWithSupervisors((List<PW_Placement__c>) records, null);
    }

    /**
     * Moves the supervisor share when Staff Supervisor changes.
     * @param records Trigger.new
     * @param oldMap Trigger.oldMap
     */
    protected override void afterUpdate(List<SObject> records, Map<Id, SObject> oldMap) {
        PW_PlacementSharingSystem.shareWithSupervisors((List<PW_Placement__c>) records, oldMap);
    }

    /**
     * Shares restored Placements again: deleting a record deletes its Apex-managed shares.
     * @param records Trigger.new
     */
    protected override void afterUndelete(List<SObject> records) {
        PW_PlacementSharingSystem.shareWithSupervisors((List<PW_Placement__c>) records, null);
    }
}
