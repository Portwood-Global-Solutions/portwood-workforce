/**
 * Turns down people without a clear background check when the role needs one. A person is clear
 * with a Background Check whose stored Status is Clear, or a Valid background check credential,
 * that has not expired by the day of the shift. This check reads only the stored status and
 * expiry date: it never calls a provider and never reads report contents. Reason:
 * BackgroundCheckNotClear.
 */
public inherited sharing class PW_BackgroundEligibilityCheck implements PW_IEligibilityCheck {
    private static final String TYPE_BACKGROUND = 'Background Check';
    private static final String STATUS_CLEAR = 'Clear';
    private static final String STATUS_VALID = 'Valid';

    /**
     * Turns down the people without a clear background check for each shift or role.
     * @param facts what the call loaded
     */
    public void apply(PW_EligibilityFacts facts) {
        for (PW_EligibilityFacts.Target target : facts.targetsInScope()) {
            List<PW_Requirement__c> needed = facts.requirementsOf(target, TYPE_BACKGROUND);
            if (needed.isEmpty() || isClear(facts, target)) {
                continue;
            }
            for (PW_Requirement__c requirement : needed) {
                facts.refuse(target, 'BackgroundCheckNotClear', requirement);
            }
        }
    }

    private static Boolean isClear(PW_EligibilityFacts facts, PW_EligibilityFacts.Target target) {
        for (SObject row : facts.rowsOf(PW_EligibilityChecksSelector.Query.BACKGROUND_CHECKS, target.contactId)) {
            PW_Background_Check__c check = (PW_Background_Check__c) row;
            if (
                check.PW_Status__c == STATUS_CLEAR && PW_EligibilityFacts.current(check.PW_Expires_On__c, target.onDay)
            ) {
                return true;
            }
        }
        for (SObject row : facts.rowsOf(PW_EligibilityChecksSelector.Query.CREDENTIALS, target.contactId)) {
            PW_Qualification__c credential = (PW_Qualification__c) row;
            Boolean isBackground =
                credential.PW_Qualification_Type__c == TYPE_BACKGROUND &&
                credential.PW_Status__c == STATUS_VALID;
            if (isBackground && PW_EligibilityFacts.current(credential.PW_Expires_On__c, target.onDay)) {
                return true;
            }
        }
        return false;
    }
}
