/**
 * Turns down people who have not signed a waiver the role needs, whose signature has expired by
 * the day of the shift, or who are minors and signed a waiver that needs a guardian's signature
 * themselves. Reasons: MissingWaiver, ExpiredWaiver, GuardianRequired.
 */
public inherited sharing class PW_WaiverEligibilityCheck implements PW_IEligibilityCheck {
    private static final String TYPE_WAIVER = 'Waiver';
    private static final String STATUS_VALID = 'Valid';
    private static final Set<String> LAPSED_STATUSES = new Set<String>{ 'Valid', 'Expired' };
    private static final String SIGNED_BY_GUARDIAN = 'Guardian';

    /**
     * Turns down the people missing a waiver for each shift or role.
     * @param facts what the call loaded
     */
    public void apply(PW_EligibilityFacts facts) {
        for (PW_EligibilityFacts.Target target : facts.targetsInScope()) {
            for (PW_Requirement__c requirement : facts.requirementsOf(target, TYPE_WAIVER)) {
                String code = reasonFor(facts, target, requirement);
                if (code != null) {
                    facts.refuse(target, code, requirement);
                }
            }
        }
    }

    private static String reasonFor(
        PW_EligibilityFacts facts,
        PW_EligibilityFacts.Target target,
        PW_Requirement__c requirement
    ) {
        Boolean lapsed = false;
        Boolean signedByGuardian = false;
        Boolean signed = false;
        for (SObject row : facts.rowsOf(PW_EligibilityChecksSelector.Query.WAIVERS, target.contactId)) {
            PW_Waiver_Acceptance__c signature = (PW_Waiver_Acceptance__c) row;
            if (signature.PW_Waiver_Template__c != requirement.PW_Waiver_Template__c) {
                continue;
            }
            Boolean counts =
                signature.PW_Status__c == STATUS_VALID &&
                PW_EligibilityFacts.current(signature.PW_Expires_On__c, target.onDay);
            signed = signed || counts;
            signedByGuardian = signedByGuardian || (counts && signature.PW_Accepted_By__c == SIGNED_BY_GUARDIAN);
            lapsed = lapsed || (!counts && LAPSED_STATUSES.contains(signature.PW_Status__c));
        }
        if (!signed) {
            return lapsed ? 'ExpiredWaiver' : 'MissingWaiver';
        }
        return !signedByGuardian && needsGuardian(facts, target, requirement) ? 'GuardianRequired' : null;
    }

    private static Boolean needsGuardian(
        PW_EligibilityFacts facts,
        PW_EligibilityFacts.Target target,
        PW_Requirement__c requirement
    ) {
        if (requirement.PW_Waiver_Template__r?.PW_Requires_Guardian__c != true) {
            return false;
        }
        Integer age = PW_EligibilityFacts.ageOn(facts.contacts.get(target.contactId)?.Birthdate, target.onDay);
        return age != null && age < facts.guardianAge;
    }
}
