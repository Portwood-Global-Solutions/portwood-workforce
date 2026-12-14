/**
 * Handles `PW_Shift__c`: before insert, every shift with no Check-In Code gets one, so the QR poster
 * and phone check-in always have something to scan, whether the shift came from a schedule, a
 * shift screen, an import, or sample data. A code someone set is kept.
 */
public inherited sharing class PW_ShiftTriggerHandler extends PW_TriggerHandler {
    /**
     * Fills in missing check-in codes.
     * @param records Trigger.new
     */
    protected override void beforeInsert(List<SObject> records) {
        PW_ShiftDomain.assignCheckInCodes((List<PW_Shift__c>) records);
    }
}
