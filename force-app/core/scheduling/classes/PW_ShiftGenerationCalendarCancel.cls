/**
 * Cancels for the Calendar part of the ShiftGeneration service: marks shifts and events cancelled
 * with their bookings and registrations, finds the shifts to offer instead, and counts the outcome.
 * PW_ShiftGenerationCalendarService saves the changes in user mode.
 */
public with sharing class PW_ShiftGenerationCalendarCancel {
    private static final String STATUS_CANCELLED = 'Cancelled';
    /** The trimmed reason. */
    public final String reason;
    /** The shifts this cancel cancels, with their active bookings. */
    public final List<PW_Shift__c> shifts = new List<PW_Shift__c>();
    /** The registrants of the cancelled events. */
    public final Set<Id> attendeeIds = new Set<Id>();
    private final List<SObject> updates = new List<SObject>();
    private final List<SObject> childUpdates = new List<SObject>();
    private Integer eventsCancelled = 0;

    /**
     * Holds the reason every cancel records.
     * @param reason why, shown in the email and saved as Cancel Reason
     */
    public PW_ShiftGenerationCalendarCancel(String reason) {
        this.reason = (reason ?? '').trim();
    }

    /**
     * Marks shifts and their active bookings cancelled.
     * @param found shifts that are not cancelled yet, with their active bookings
     */
    public void cancelShifts(List<PW_Shift__c> found) {
        String saved = reason.left(255);
        Datetime now = Datetime.now();
        shifts.addAll(found);
        for (PW_Shift__c shift : found) {
            updates.add(new PW_Shift__c(Id = shift.Id, PW_Status__c = STATUS_CANCELLED, PW_Cancel_Reason__c = saved));
            for (PW_Assignment__c booking : shift.PW_Assignments__r) {
                childUpdates.add(
                    new PW_Assignment__c(
                        Id = booking.Id,
                        PW_Status__c = STATUS_CANCELLED,
                        PW_Cancelled_On__c = now,
                        PW_Cancel_Reason__c = saved
                    )
                );
            }
        }
    }

    /**
     * Marks events and their active registrations cancelled.
     * @param found the events with their active registrations
     */
    public void cancelEvents(List<PW_Event__c> found) {
        eventsCancelled += found.size();
        for (PW_Event__c event : found) {
            updates.add(new PW_Event__c(Id = event.Id, PW_Status__c = STATUS_CANCELLED));
            for (PW_Registration__c registration : event.PW_Registrations__r) {
                childUpdates.add(new PW_Registration__c(Id = registration.Id, PW_Status__c = STATUS_CANCELLED));
                attendeeIds.add(registration.PW_Registrant__c);
            }
        }
        attendeeIds.remove(null);
    }

    /**
     * The records to save, in one update: shifts and events first, then their bookings and
     * registrations.
     * @return the changed records
     */
    public List<SObject> changes() {
        List<SObject> records = new List<SObject>(updates);
        records.addAll(childUpdates);
        return records;
    }

    /**
     * The soonest open shift in each cancelled shift's role.
     * @param selector the queries
     * @return the offered shift by role id
     */
    public Map<Id, PW_Shift__c> alternatives(PW_ShiftGenerationCalendarSelector selector) {
        Set<Id> roleIds = new Set<Id>();
        for (PW_Shift__c shift : shifts) {
            roleIds.add(shift.PW_Role__c);
        }
        List<PW_Shift__c> open = selector.selectAlternatives(
            roleIds,
            new Map<Id, PW_Shift__c>(shifts).keySet(),
            Datetime.now()
        );
        Map<Id, PW_Shift__c> soonestByRole = new Map<Id, PW_Shift__c>();
        for (Integer index = open.size() - 1; index >= 0; index--) {
            soonestByRole.put(open[index].PW_Role__c, open[index]);
        }
        return soonestByRole;
    }

    /**
     * What the cancel did.
     * @param peopleNotified how many people booked on the shifts were told
     * @return the outcome
     */
    public PW_CancelOutcomeDto outcome(Integer peopleNotified) {
        PW_CancelOutcomeDto result = new PW_CancelOutcomeDto();
        result.shiftsCancelled = shifts.size();
        result.eventsCancelled = eventsCancelled;
        result.peopleNotified = peopleNotified;
        result.attendeesNotified = attendeeIds.size();
        return result;
    }
}
