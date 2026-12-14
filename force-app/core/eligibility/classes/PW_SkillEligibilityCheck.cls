/**
 * Turns down people who do not have a skill the role needs. Reason: MissingSkill.
 */
public inherited sharing class PW_SkillEligibilityCheck implements PW_IEligibilityCheck {
    private static final String TYPE_SKILL = 'Skill';

    /**
     * Turns down the people missing a skill for each shift or role.
     * @param facts what the call loaded
     */
    public void apply(PW_EligibilityFacts facts) {
        for (PW_EligibilityFacts.Target target : facts.targetsInScope()) {
            List<PW_Requirement__c> needed = facts.requirementsOf(target, TYPE_SKILL);
            if (needed.isEmpty()) {
                continue;
            }
            Set<Id> held = new Set<Id>();
            for (SObject row : facts.rowsOf(PW_EligibilityChecksSelector.Query.SKILLS, target.contactId)) {
                held.add(((PW_Volunteer_Skill__c) row).PW_Skill__c);
            }
            for (PW_Requirement__c requirement : needed) {
                if (requirement.PW_Skill__c != null && !held.contains(requirement.PW_Skill__c)) {
                    facts.refuse(target, 'MissingSkill', requirement);
                }
            }
        }
    }
}
