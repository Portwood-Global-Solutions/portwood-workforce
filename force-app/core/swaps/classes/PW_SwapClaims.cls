/**
 * The rules for claiming a swap: who can see a shift (its own setting, else its role's, else its
 * program's, with invites by shift, role, or program), double booking, and the order the refusals
 * are checked in. Reads only through PW_SwapsSwapsSystem.
 */
public inherited sharing class PW_SwapClaims {
    private static final String INVITE_ONLY = 'Invite Only';

    /**
     * Who can see a shift: its own setting, else its role's, else its program's.
     * @param shift the shift, read with its role and program
     * @return true when it is Invite Only
     */
    public static Boolean isInviteOnly(PW_Shift__c shift) {
        String visibility = shift.PW_Visibility__c;
        if (visibility == null || visibility == 'Same as Role') {
            visibility = shift.PW_Role__r?.PW_Visibility__c;
        }
        if (visibility == null || visibility == 'Same as Program') {
            visibility = shift.PW_Role__r?.PW_Program__r?.PW_Visibility__c;
        }
        return visibility == INVITE_ONLY;
    }

    /**
     * The shifts a person may see: every shift that is not Invite Only, and the Invite Only ones
     * they were invited to.
     * @param contactId the person
     * @param shifts the shifts, read with their role and program
     * @return the Ids of the shifts they may see
     */
    public static Set<Id> visibleShifts(Id contactId, List<PW_Shift__c> shifts) {
        Set<Id> visible = new Set<Id>();
        List<PW_Shift__c> inviteOnly = new List<PW_Shift__c>();
        for (PW_Shift__c shift : shifts) {
            if (isInviteOnly(shift)) {
                inviteOnly.add(shift);
            } else {
                visible.add(shift.Id);
            }
        }
        visible.addAll(PW_SwapsSwapsSystem.invitedShifts(contactId, inviteOnly));
        return visible;
    }

    /**
     * Whether any booking's shift overlaps a shift.
     * @param bookings the person's live bookings, read with their shift times
     * @param shift the shift
     * @return true when one overlaps
     */
    public static Boolean overlaps(List<PW_Assignment__c> bookings, PW_Shift__c shift) {
        Datetime ends = PW_SwapRules.endOf(shift);
        for (PW_Assignment__c booking : bookings) {
            if (booking.PW_Shift__r.PW_Start__c < ends && PW_SwapRules.endOf(booking.PW_Shift__r) > shift.PW_Start__c) {
                return true;
            }
        }
        return false;
    }

    /**
     * Refuses a claim the person may not make, most basic reason first: a swap they cannot see,
     * their own offer, one already taken, too soon, a time they are booked, then Eligibility.
     * @param swap the swap, read and locked, or null
     * @param contactId the person claiming
     */
    public static void refuseClaim(PW_Shift_Swap__c swap, Id contactId) {
        PW_Shift__c shift = requireVisible(swap, contactId);
        if (swap.PW_Offered_Booking__r.PW_Contact__c == contactId) {
            throw PW_SwapRules.labeled(PW_SwapRules.OWN_OFFER, 'The person offered this shift');
        }
        if (swap.PW_Status__c != PW_SwapRules.OFFERED) {
            throw PW_SwapRules.labeled(PW_SwapRules.ALREADY_CLAIMED, 'The swap is ' + swap.PW_Status__c);
        }
        PW_SwapRules.refuseTooLate(shift);
        refuseBusy(contactId, shift);
    }

    // A missing swap and one the person cannot see answer the same, so neither can be probed.
    private static PW_Shift__c requireVisible(PW_Shift_Swap__c swap, Id contactId) {
        PW_Shift__c shift = swap == null ? null : PW_SwapRules.shiftOf(swap);
        if (shift == null || !visibleShifts(contactId, new List<PW_Shift__c>{ shift }).contains(shift.Id)) {
            throw PW_Exception.notAuthorized('The swap is missing or the person cannot see its shift');
        }
        return shift;
    }

    private static void refuseBusy(Id contactId, PW_Shift__c shift) {
        List<PW_Assignment__c> mine = PW_SwapsSwapsSystem.liveBookingsBetween(
            contactId,
            shift.PW_Start__c,
            PW_SwapRules.endOf(shift)
        );
        if (overlaps(mine, shift)) {
            throw PW_SwapRules.labeled(PW_SwapRules.OVERLAP, 'The person has a booking at that time');
        }
        Set<String> cleared = PW_SwapEligibility.cleared(new Set<Id>{ contactId }, new Set<Id>{ shift.Id });
        if (!cleared.contains(PW_SwapEligibility.key(contactId, shift.Id))) {
            throw PW_SwapRules.labeled(PW_SwapRules.NOT_ELIGIBLE, 'Eligibility did not clear the person');
        }
    }
}
