/**
 * The rules every shift swap call follows: who may call, the label keys, and the swap cutoff. The
 * rules for claiming are in PW_SwapClaims. Each rule that refuses throws a PW_Exception with the label key
 * the contract names. Nothing here queries except through PW_SwapsSwapsSystem.
 */
public inherited sharing class PW_SwapRules {
    public static final String NOT_YOURS = 'PW_Error_Swp_Not_Yours';
    public static final String TOO_LATE = 'PW_Error_Swp_Too_Late';
    public static final String ALREADY_CLAIMED = 'PW_Error_Swp_Already_Claimed';
    public static final String OWN_OFFER = 'PW_Error_Swp_Own_Offer';
    public static final String NOT_ELIGIBLE = 'PW_Error_Asg_Not_Eligible';
    public static final String OVERLAP = 'PW_Error_Asg_Overlap';
    public static final String TOO_MANY = 'PW_Error_Too_Many';
    public static final String NOT_FOUND = 'PW_Error_Not_Found';
    public static final String OFFERED = 'Offered';
    public static final String CLAIMED = 'Claimed';
    public static final String APPROVED = 'Approved';
    public static final String DECLINED = 'Declined';
    public static final String CONFIRMED = 'Confirmed';
    private static final Integer DEFAULT_CUTOFF_HOURS = 12;

    @TestVisible
    private static Decimal cutoffHoursOverride;
    @TestVisible
    private static Boolean autoApproveOverride;

    /**
     * Fails closed unless the identity is a signed-in person acting for themselves.
     * @param identity the resolved portal identity
     * @return the person's Contact Id
     */
    public static Id requireSelf(PW_Identity identity) {
        if (identity == null || !identity.hasScope(PW_Identity.SCOPE_SELF)) {
            throw PW_Exception.notAuthorized('Swaps need a signed-in person');
        }
        return identity.contactId;
    }

    /**
     * Builds an error with a label key.
     * @param key the label key
     * @param detail what went wrong, for the log
     * @return the error
     */
    public static PW_Exception labeled(String key, String detail) {
        return new PW_Exception(detail).withLabelKey(key);
    }

    /**
     * Keeps an Id only when it is of the type expected, so a forged Id of another type reads nothing.
     * @param recordId the Id from the client
     * @param expected the type it must be
     * @return the Id, or null
     */
    public static Id ofType(Id recordId, SObjectType expected) {
        return recordId?.getSObjectType() == expected ? recordId : null;
    }

    /**
     * Refuses a note over the limit.
     * @param note the note, or null
     * @param maxLength the most characters allowed
     */
    public static void checkNote(String note, Integer maxLength) {
        if (note != null && note.length() > maxLength) {
            throw PW_Exception.validation(
                PW_Exception.LABEL_VALIDATION,
                'The note is over ' + maxLength + ' characters'
            );
        }
    }

    /**
     * Whether swaps approve themselves when claimed (Approve Swaps Automatically).
     * @return true when they do
     */
    public static Boolean autoApprove() {
        return autoApproveOverride ?? (settings()?.PW_Auto_Approve_Swaps__c == true);
    }

    /**
     * The earliest start a shift may have to be offered or claimed now.
     * @return now plus Swap Cutoff (Hours Before)
     */
    public static Datetime cutoffFromNow() {
        Decimal hours = cutoffHoursOverride ?? settings()?.PW_Swap_Cutoff_Hours__c;
        return Datetime.now().addHours(hours == null ? DEFAULT_CUTOFF_HOURS : hours.intValue());
    }

    /**
     * Refuses a shift that starts inside the swap cutoff. A shift exactly at the cutoff is allowed.
     * @param shift the shift
     */
    public static void refuseTooLate(PW_Shift__c shift) {
        if (shift.PW_Start__c == null || shift.PW_Start__c < cutoffFromNow()) {
            throw labeled(TOO_LATE, 'The shift starts inside the swap cutoff');
        }
    }

    /**
     * The offered shift of a swap.
     * @param swap the swap, read with its booking and shift
     * @return the shift
     */
    public static PW_Shift__c shiftOf(PW_Shift_Swap__c swap) {
        return swap.PW_Offered_Booking__r.PW_Shift__r;
    }

    /**
     * When a shift ends; an hour after it starts when it has no end.
     * @param shift the shift
     * @return the end
     */
    public static Datetime endOf(PW_Shift__c shift) {
        return shift.PW_End__c ?? shift.PW_Start__c.addHours(1);
    }

    /**
     * The latest end of some shifts.
     * @param shifts the shifts, at least one
     * @return the latest end
     */
    public static Datetime latestEnd(List<PW_Shift__c> shifts) {
        Datetime latest = shifts[0].PW_Start__c;
        for (PW_Shift__c shift : shifts) {
            Datetime ends = endOf(shift);
            latest = ends > latest ? ends : latest;
        }
        return latest;
    }

    private static PW_Settings__mdt settings() {
        return PW_Settings__mdt.getInstance('Default');
    }
}
