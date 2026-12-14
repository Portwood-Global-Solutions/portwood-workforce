/**
 * Turns down people younger than the role's Minimum Age, or than a Minimum Age requirement on the
 * role, on the day of the shift. A person with no birthdate on file is turned down too when the
 * role has a minimum age, since their age cannot be confirmed. Reason: BelowMinimumAge.
 */
public inherited sharing class PW_AgeEligibilityCheck implements PW_IEligibilityCheck {
    private static final String CODE = 'BelowMinimumAge';
    private static final String TYPE_MINIMUM_AGE = 'Minimum Age';

    /**
     * Turns down the people too young for each shift or role.
     * @param facts what the call loaded
     */
    public void apply(PW_EligibilityFacts facts) {
        for (PW_EligibilityFacts.Target target : facts.targetsInScope()) {
            List<PW_Requirement__c> requirements = facts.requirementsOf(target, TYPE_MINIMUM_AGE);
            if (target.minimumAge == null && requirements.isEmpty()) {
                continue;
            }
            Integer age = PW_EligibilityFacts.ageOn(facts.contacts.get(target.contactId)?.Birthdate, target.onDay);
            if (tooYoung(age, target.minimumAge)) {
                facts.refuse(target, CODE, null);
                continue;
            }
            for (PW_Requirement__c requirement : requirements) {
                if (tooYoung(age, requirement.PW_Minimum_Age__c)) {
                    facts.refuse(target, CODE, requirement);
                    break;
                }
            }
        }
    }

    private static Boolean tooYoung(Integer age, Decimal minimumAge) {
        return minimumAge != null && minimumAge > 0 && (age == null || age < minimumAge);
    }
}
