/**
 * Turns down people who lack a training or certification credential the role needs, or whose
 * credential has expired by the day of the shift. A credential matches a requirement by its Course
 * or by its Credential Name. Only a Valid credential counts; a Pending one is still missing.
 * Reasons: MissingTraining, ExpiredCredential.
 */
public inherited sharing class PW_QualificationEligibilityCheck implements PW_IEligibilityCheck {
    private static final List<String> REQUIREMENT_TYPES = new List<String>{ 'Training', 'Certification' };
    private static final String TYPE_BACKGROUND = 'Background Check';
    private static final String STATUS_VALID = 'Valid';
    private static final Set<String> LAPSED_STATUSES = new Set<String>{ 'Valid', 'Expired' };

    /**
     * Turns down the people missing a credential for each shift or role.
     * @param facts what the call loaded
     */
    public void apply(PW_EligibilityFacts facts) {
        for (PW_EligibilityFacts.Target target : facts.targetsInScope()) {
            for (String requirementType : REQUIREMENT_TYPES) {
                for (PW_Requirement__c requirement : facts.requirementsOf(target, requirementType)) {
                    String code = reasonFor(
                        facts.rowsOf(PW_EligibilityChecksSelector.Query.CREDENTIALS, target.contactId),
                        requirement,
                        target.onDay
                    );
                    if (code != null) {
                        facts.refuse(target, code, requirement);
                    }
                }
            }
        }
    }

    private static String reasonFor(List<SObject> held, PW_Requirement__c requirement, Date onDay) {
        Boolean lapsed = false;
        for (SObject row : held) {
            PW_Qualification__c credential = (PW_Qualification__c) row;
            if (!matches(credential, requirement)) {
                continue;
            }
            if (
                credential.PW_Status__c == STATUS_VALID &&
                PW_EligibilityFacts.current(credential.PW_Expires_On__c, onDay)
            ) {
                return null;
            }
            lapsed = lapsed || LAPSED_STATUSES.contains(credential.PW_Status__c);
        }
        return lapsed ? 'ExpiredCredential' : 'MissingTraining';
    }

    private static Boolean matches(PW_Qualification__c credential, PW_Requirement__c requirement) {
        if (credential.PW_Qualification_Type__c == TYPE_BACKGROUND) {
            return false;
        }
        if (requirement.PW_Course__c != null && credential.PW_Course__c == requirement.PW_Course__c) {
            return true;
        }
        return String.isNotBlank(requirement.PW_Qualification_Name__c) &&
            requirement.PW_Qualification_Name__c.equalsIgnoreCase(credential.PW_Qualification_Name__c);
    }
}
