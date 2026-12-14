/**
 * Asks Eligibility once for every person and shift a swap call needs. Capacity does not matter to
 * a swap, because the claimant takes the spot the offerer gives up, so a CapacityFull reason never
 * blocks one.
 */
public inherited sharing class PW_SwapEligibility {
    private static final String CAPACITY_FULL = 'CapacityFull';

    /**
     * The key for one person on one shift.
     * @param contactId the person
     * @param shiftId the shift
     * @return the key
     */
    public static String key(Id contactId, Id shiftId) {
        return contactId + ':' + shiftId;
    }

    /**
     * The people and shifts Eligibility clears for a swap, in one call.
     * @param contactIds the people; a null is left out
     * @param shiftIds the shifts
     * @return the keys (see key) of each person cleared for each shift
     */
    public static Set<String> cleared(Set<Id> contactIds, Set<Id> shiftIds) {
        Set<String> keys = new Set<String>();
        Set<Id> people = new Set<Id>(contactIds);
        people.remove(null);
        if (people.isEmpty() || shiftIds.isEmpty()) {
            return keys;
        }
        for (
            PW_EligibilityResultDto answer : PW_EligibilityServices.checks()
                .checkEligibility(new List<Id>(people), new List<Id>(shiftIds))
        ) {
            if (clears(answer)) {
                keys.add(key(answer.contactId, answer.shiftId));
            }
        }
        return keys;
    }

    /**
     * The claimants and shifts of claimed swaps, cleared in one call.
     * @param swaps the swaps, read with their claimant and shift
     * @return the keys (see key) of each claimant cleared for each shift
     */
    public static Set<String> clearedClaimants(List<PW_Shift_Swap__c> swaps) {
        Set<Id> claimants = new Set<Id>();
        Set<Id> shiftIds = new Set<Id>();
        for (PW_Shift_Swap__c swap : swaps) {
            claimants.add(swap.PW_Claimant__c);
            shiftIds.add(swap.PW_Offered_Booking__r.PW_Shift__c);
        }
        return cleared(claimants, shiftIds);
    }

    private static Boolean clears(PW_EligibilityResultDto answer) {
        if (answer.eligible == true || answer.reasons == null) {
            return answer.eligible == true;
        }
        Boolean blocked = answer.reasons.isEmpty();
        for (PW_EligibilityReasonDto reason : answer.reasons) {
            blocked = blocked || (reason.blocking == true && reason.code != CAPACITY_FULL);
        }
        return !blocked;
    }
}
