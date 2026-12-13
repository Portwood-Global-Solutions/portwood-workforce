/**
 * The writes a swap decision makes. Approving cancels the offered booking (Cancel Reason
 * "Swapped") and books the claimant on the same shift, Confirmed, with Source Swap and the same
 * Worker Type, so the shift's filled count does not change. Declining changes only the swap.
 * Collects every change first, so a call of any size saves in one update and one insert.
 */
public inherited sharing class PW_SwapMoves {
    private static final String DEFAULT_WORKER_TYPE = 'Volunteer';
    private static final String STATUS_CANCELLED = 'Cancelled';

    @TestVisible
    private static List<PW_Assignment_Changed__e> published = new List<PW_Assignment_Changed__e>();

    /** The swaps approved, in order. */
    public final List<PW_Shift_Swap__c> approved = new List<PW_Shift_Swap__c>();
    /** The swaps declined. */
    public final List<PW_Shift_Swap__c> declined = new List<PW_Shift_Swap__c>();
    /** The offered bookings to cancel, one per approved swap. */
    public final List<PW_Assignment__c> cancelled = new List<PW_Assignment__c>();
    /** The claimants' new bookings, one per approved swap. */
    public final List<PW_Assignment__c> created = new List<PW_Assignment__c>();

    /**
     * Approves a claimed swap.
     * @param swap the swap, read with its offered booking
     * @param approverId the coordinator, or null when the org approves swaps automatically
     */
    public void approve(PW_Shift_Swap__c swap, Id approverId) {
        PW_Assignment__c offered = swap.PW_Offered_Booking__r;
        swap.PW_Status__c = PW_SwapRules.APPROVED;
        swap.PW_Approved_By__c = approverId;
        approved.add(swap);
        cancelled.add(
            new PW_Assignment__c(
                Id = offered.Id,
                PW_Status__c = STATUS_CANCELLED,
                PW_Cancel_Reason__c = 'Swapped',
                PW_Cancelled_On__c = Datetime.now()
            )
        );
        created.add(
            new PW_Assignment__c(
                PW_Shift__c = offered.PW_Shift__c,
                PW_Contact__c = swap.PW_Claimant__c,
                PW_Status__c = PW_SwapRules.CONFIRMED,
                PW_Source__c = 'Swap',
                PW_Worker_Type__c = offered.PW_Worker_Type__c ?? DEFAULT_WORKER_TYPE
            )
        );
    }

    /**
     * Declines a claimed swap.
     * @param swap the swap
     */
    public void decline(PW_Shift_Swap__c swap) {
        swap.PW_Status__c = PW_SwapRules.DECLINED;
        declined.add(swap);
    }

    /**
     * Every record to update: swaps first, then bookings, so the update holds two chunks at most.
     * @return the records
     */
    public List<SObject> changed() {
        List<SObject> rows = new List<SObject>();
        rows.addAll(approved);
        rows.addAll(declined);
        rows.addAll(cancelled);
        return rows;
    }

    /**
     * After the save: publishes Assignment Changed for both bookings of each approved swap and
     * queues the approval emails to both people.
     * @param notices the emails to send
     */
    public void announce(PW_SwapNotices notices) {
        List<PW_Assignment_Changed__e> events = new List<PW_Assignment_Changed__e>();
        for (Integer i = 0; i < approved.size(); i++) {
            PW_Shift_Swap__c swap = approved[i];
            events.add(changeEvent(swap.PW_Offered_Booking__r, STATUS_CANCELLED));
            events.add(changeEvent(created[i], 'Booked'));
            notices.add(swap, swap.PW_Offered_Booking__r.PW_Contact__c, 'PW_Swap_Approved');
            notices.add(swap, swap.PW_Claimant__c, 'PW_Swap_Approved');
        }
        if (!events.isEmpty()) {
            EventBus.publish(events);
            published.addAll(events);
        }
    }

    private static PW_Assignment_Changed__e changeEvent(PW_Assignment__c booking, String change) {
        Boolean cancel = change == STATUS_CANCELLED;
        return new PW_Assignment_Changed__e(
            PW_Record_Id__c = booking.Id,
            PW_Shift_Id__c = booking.PW_Shift__c,
            PW_Contact_Id__c = booking.PW_Contact__c,
            PW_Change_Type__c = change,
            PW_Old_Status__c = cancel ? PW_SwapRules.CONFIRMED : null,
            PW_New_Status__c = cancel ? STATUS_CANCELLED : PW_SwapRules.CONFIRMED
        );
    }
}
