/**
 * Turns down people already booked (Requested, Confirmed, or Checked In) on another shift whose
 * time overlaps the shift. Role clearance has no dates, so it never runs this check. Reason:
 * Overlap.
 */
public inherited sharing class PW_OverlapEligibilityCheck implements PW_IEligibilityCheck {
    /**
     * Turns down the people booked elsewhere at the time of each shift.
     * @param facts what the call loaded
     */
    public void apply(PW_EligibilityFacts facts) {
        for (PW_EligibilityFacts.Target target : facts.targetsInScope()) {
            PW_Shift__c shift = target.shift;
            if (shift?.PW_Start__c == null || shift.PW_End__c == null) {
                continue;
            }
            for (SObject row : facts.rowsOf(PW_EligibilityChecksSelector.Query.BOOKINGS, target.contactId)) {
                PW_Assignment__c booking = (PW_Assignment__c) row;
                if (booking.PW_Shift__c != shift.Id && overlaps(booking.PW_Shift__r, shift)) {
                    facts.refuse(target, 'Overlap', null);
                    break;
                }
            }
        }
    }

    private static Boolean overlaps(PW_Shift__c other, PW_Shift__c shift) {
        return other?.PW_Start__c != null &&
            other.PW_End__c != null &&
            other.PW_Start__c < shift.PW_End__c &&
            other.PW_End__c > shift.PW_Start__c;
    }
}
