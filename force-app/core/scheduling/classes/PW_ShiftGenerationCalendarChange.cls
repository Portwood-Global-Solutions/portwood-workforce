/**
 * Bulk edits for the Calendar part of the ShiftGeneration service: applies one change to a shift
 * and remembers which shifts moved or gained spots.
 */
public with sharing class PW_ShiftGenerationCalendarChange {
    private final PW_ShiftChangeDto change;
    private final Integer moveMinutes;
    /** Shifts whose time or place changed. */
    public final Set<Id> movedIds = new Set<Id>();
    /** Shifts whose People Needed went up. */
    public final Set<Id> raisedIds = new Set<Id>();

    /**
     * Holds the change to apply.
     * @param change the change
     */
    public PW_ShiftGenerationCalendarChange(PW_ShiftChangeDto change) {
        this.change = change;
        this.moveMinutes = change.moveMinutes ?? 0;
    }

    /**
     * Builds the update for one shift.
     * @param shift the shift as it is, with Filled
     * @return the shift's update
     */
    public PW_Shift__c apply(PW_Shift__c shift) {
        Datetime startsAt = shift.PW_Start__c.addMinutes(moveMinutes);
        Integer minutes = change.newDurationMinutes ??
            ((shift.PW_End__c.getTime() - shift.PW_Start__c.getTime()) / 60000).intValue();
        PW_Shift__c updated = new PW_Shift__c(
            Id = shift.Id,
            PW_Start__c = startsAt,
            PW_End__c = startsAt.addMinutes(minutes),
            PW_Location__c = change.locationId ?? shift.PW_Location__c,
            PW_Capacity__c = change.capacity ?? shift.PW_Capacity__c,
            PW_Visibility__c = String.isBlank(change.visibility) ? shift.PW_Visibility__c : change.visibility
        );
        if (
            updated.PW_Start__c != shift.PW_Start__c ||
            updated.PW_End__c != shift.PW_End__c ||
            updated.PW_Location__c != shift.PW_Location__c
        ) {
            movedIds.add(shift.Id);
        }
        if (updated.PW_Capacity__c < (shift.PW_Filled__c ?? 0)) {
            throw PW_Exception.validation(
                'PW_Error_Shf_Capacity_Below_Filled',
                'More people are booked than the new number'
            );
        }
        if (updated.PW_Capacity__c > shift.PW_Capacity__c) {
            raisedIds.add(shift.Id);
        }
        if (change.roleId != null) {
            updated.PW_Role__c = change.roleId;
        }
        return updated;
    }
}
