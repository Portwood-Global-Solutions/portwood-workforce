/**
 * Turns down people whose Volunteer Status is Do Not Place, and newcomers (Prospect or Applicant)
 * with a screening step that is not passed or waived. Reasons: DoNotPlace, ScreeningIncomplete.
 */
public inherited sharing class PW_StatusEligibilityCheck implements PW_IEligibilityCheck {
    /** Volunteer Statuses of people who may still be going through screening. */
    public static final Set<String> NEWCOMER_STATUSES = new Set<String>{ 'Prospect', 'Applicant' };

    private static final String DO_NOT_PLACE = 'Do Not Place';

    /**
     * Turns down the people their status keeps from any shift or role.
     * @param facts what the call loaded
     */
    public void apply(PW_EligibilityFacts facts) {
        for (PW_EligibilityFacts.Target target : facts.targetsInScope()) {
            String status = facts.contacts.get(target.contactId)?.PW_Volunteer_Status__c;
            if (status == DO_NOT_PLACE) {
                facts.refuse(target, 'DoNotPlace', null);
            } else if (
                NEWCOMER_STATUSES.contains(status) &&
                !facts.rowsOf(PW_EligibilityChecksSelector.Query.SCREENINGS, target.contactId).isEmpty()
            ) {
                facts.refuse(target, 'ScreeningIncomplete', null);
            }
        }
    }
}
