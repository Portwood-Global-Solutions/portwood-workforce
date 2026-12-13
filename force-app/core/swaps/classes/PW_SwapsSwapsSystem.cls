/**
 * Record access for the portal side of shift swaps and for the hourly expiry job.
 *
 * Why system mode and without sharing: in small org mode the person offering or claiming a shift is
 * the portal guest user, which holds no object permissions and no sharing (by design, see the
 * guest-safe endpoint standards), and the expiry job must reach every open swap whoever owns it.
 * Only PW_SwapsSwapsService calls this class, after PW_IdentityResolver has resolved the session.
 * Every read for a person filters by the resolved identity's Contact (their own bookings, their own
 * offers, offers they may claim), and nothing here returns records to a client: the service turns
 * them into SwapOffer DTOs.
 */
public without sharing class PW_SwapsSwapsSystem {
    /** Booking statuses that hold a person on a shift at its time. */
    public static final Set<String> LIVE = new Set<String>{ 'Confirmed', 'Checked In', 'Waitlisted', 'Requested' };
    /** Swap statuses that are still open. */
    public static final Set<String> OPEN = new Set<String>{ 'Offered', 'Claimed' };
    private static final String IN_ORDER = ' ORDER BY PW_Offered_Booking__r.PW_Shift__r.PW_Start__c ASC, Id ASC LIMIT :maxRows';

    /**
     * Reads one booking with its shift, only when it belongs to the person.
     * @param assignmentId the booking
     * @param contactId the resolved identity's Contact
     * @return the booking, or null when it is not theirs
     */
    public static PW_Assignment__c bookingOfContact(Id assignmentId, Id contactId) {
        List<PW_Assignment__c> found = [
            SELECT
                Id,
                PW_Contact__c,
                PW_Contact__r.Name,
                PW_Status__c,
                PW_Worker_Type__c,
                PW_Shift__c,
                PW_Shift__r.Name,
                PW_Shift__r.PW_Start__c,
                PW_Shift__r.PW_End__c
            FROM PW_Assignment__c
            WHERE Id = :assignmentId AND PW_Contact__c = :contactId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        return found.isEmpty() ? null : found[0];
    }

    /**
     * Reads the resolved person's own name, for the swap and its email.
     * @param contactId the resolved identity's Contact
     * @return the Contact with its name, or null
     */
    public static Contact personOf(Id contactId) {
        List<Contact> found = [SELECT Id, Name FROM Contact WHERE Id = :contactId WITH SYSTEM_MODE LIMIT 1];
        return found.isEmpty() ? null : found[0];
    }

    /**
     * Reads the open offer on a booking, if there is one.
     * @param assignmentId the booking
     * @return the open swap, or null
     */
    public static PW_Shift_Swap__c openOfferOn(Id assignmentId) {
        List<PW_Shift_Swap__c> found = swaps(
            'PW_Offered_Booking__c = :assignmentId AND PW_Status__c IN :open' + IN_ORDER,
            new Map<String, Object>{ 'assignmentId' => assignmentId, 'open' => OPEN, 'maxRows' => 1 }
        );
        return found.isEmpty() ? null : found[0];
    }

    /**
     * Reads one swap and locks it, so two people cannot claim it at once.
     * @param swapId the swap
     * @return the swap, or null
     */
    public static PW_Shift_Swap__c swapForUpdate(Id swapId) {
        List<PW_Shift_Swap__c> found = swaps(
            'Id = :swapId LIMIT 1 FOR UPDATE',
            new Map<String, Object>{ 'swapId' => swapId }
        );
        return found.isEmpty() ? null : found[0];
    }

    /**
     * Reads open offers on shifts that start after a time, offered by anyone but the person.
     * @param contactId the resolved identity's Contact
     * @param startsAfter the earliest start, the swap cutoff from now
     * @param maxRows the most offers to read
     * @return the offers, soonest first
     */
    public static List<PW_Shift_Swap__c> offersFor(Id contactId, Datetime startsAfter, Integer maxRows) {
        return swaps(
            'PW_Status__c = \'Offered\' AND PW_Offered_Booking__r.PW_Contact__c != :contactId AND ' +
                'PW_Offered_Booking__r.PW_Shift__r.PW_Start__c >= :startsAfter' +
                IN_ORDER,
            new Map<String, Object>{ 'contactId' => contactId, 'startsAfter' => startsAfter, 'maxRows' => maxRows }
        );
    }

    /**
     * Reads the person's bookings on shifts that overlap a time span.
     * @param contactId the resolved identity's Contact
     * @param fromTime the start of the span
     * @param toTime the end of the span
     * @return the live bookings with their shift times
     */
    public static List<PW_Assignment__c> liveBookingsBetween(Id contactId, Datetime fromTime, Datetime toTime) {
        return [
            SELECT Id, PW_Shift__c, PW_Shift__r.PW_Start__c, PW_Shift__r.PW_End__c
            FROM PW_Assignment__c
            WHERE
                PW_Contact__c = :contactId
                AND PW_Status__c IN :LIVE
                AND PW_Shift__r.PW_Start__c < :toTime
                AND PW_Shift__r.PW_End__c > :fromTime
            WITH SYSTEM_MODE
            LIMIT 2000
        ];
    }

    /**
     * Finds which Invite Only shifts the person was invited to, by shift, role, or program.
     * @param contactId the resolved identity's Contact
     * @param shifts the shifts, read with their role and program
     * @return the Ids of the shifts the person was invited to
     */
    public static Set<Id> invitedShifts(Id contactId, List<PW_Shift__c> shifts) {
        Set<Id> invited = new Set<Id>();
        if (shifts.isEmpty()) {
            return invited;
        }
        Set<Id> keys = new Set<Id>();
        for (PW_Shift__c shift : shifts) {
            keys.addAll(new Set<Id>{ shift.Id, shift.PW_Role__c, shift.PW_Role__r?.PW_Program__c });
        }
        keys.remove(null);
        Set<Id> granted = new Set<Id>();
        for (PW_Invite__c invite : [
            SELECT PW_Shift__c, PW_Role__c, PW_Program__c
            FROM PW_Invite__c
            WHERE PW_Contact__c = :contactId AND (PW_Shift__c IN :keys OR PW_Role__c IN :keys OR PW_Program__c IN :keys)
            WITH SYSTEM_MODE
            LIMIT 2000
        ]) {
            granted.addAll(new Set<Id>{ invite.PW_Shift__c, invite.PW_Role__c, invite.PW_Program__c });
        }
        for (PW_Shift__c shift : shifts) {
            if (
                granted.contains(shift.Id) ||
                granted.contains(shift.PW_Role__c) ||
                granted.contains(shift.PW_Role__r?.PW_Program__c)
            ) {
                invited.add(shift.Id);
            }
        }
        return invited;
    }

    /**
     * Reads open swaps on shifts that started by a time, for the expiry job.
     * @param asOf the time
     * @param maxRows the most swaps to read
     * @return the swaps
     */
    public static List<PW_Shift_Swap__c> staleSwaps(Datetime asOf, Integer maxRows) {
        return [
            SELECT Id, PW_Status__c
            FROM PW_Shift_Swap__c
            WHERE PW_Status__c IN :OPEN AND PW_Offered_Booking__r.PW_Shift__r.PW_Start__c <= :asOf
            WITH SYSTEM_MODE
            LIMIT :maxRows
        ];
    }

    /**
     * Saves changed and new records in system mode, all or nothing.
     * @param changed records to update, of any Portwood swap object
     * @param created records to insert
     */
    public static void save(List<SObject> changed, List<SObject> created) {
        if (!changed.isEmpty()) {
            Database.update(changed, true, AccessLevel.SYSTEM_MODE);
        }
        if (!created.isEmpty()) {
            Database.insert(created, true, AccessLevel.SYSTEM_MODE);
        }
    }

    /**
     * Inserts one new offer in system mode.
     * @param swap the offer
     */
    public static void insertOffer(PW_Shift_Swap__c swap) {
        Database.insert(swap, true, AccessLevel.SYSTEM_MODE);
    }

    // The rest of the query after WHERE: the condition, then its order, limit, or lock.
    private static List<PW_Shift_Swap__c> swaps(String conditionAndTail, Map<String, Object> binds) {
        return (List<PW_Shift_Swap__c>) Database.queryWithBinds(
            'SELECT ' + PW_SwapsSwapsSelector.SWAP_FIELDS + ' FROM PW_Shift_Swap__c WHERE ' + conditionAndTail,
            binds,
            AccessLevel.SYSTEM_MODE
        );
    }
}
