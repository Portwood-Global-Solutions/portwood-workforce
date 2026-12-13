/**
 * Which required steps of some screening plans each person still has to finish: the check behind
 * clearance (PW_ScreeningPipelineClearance) and the Screening Cleared email
 * (PW_ScreeningPipelineDecisions). A step is done when it is Passed or Waived, or, for a Training
 * step with a course, when the person has a current pass of that course. Reads through the reads it
 * is given: PW_ScreeningPipelineSelector in user mode for staff, PW_ScreeningPipelineSystem for
 * portal paths.
 */
public with sharing class PW_ScreeningPipelineProgress {
    private static final String TRAINING = 'Training';

    private final Map<Id, List<PW_Screening_Step__c>> stepsOf = new Map<Id, List<PW_Screening_Step__c>>();
    private final Set<String> finished = new Set<String>();

    /**
     * Reads the steps of some plans and what some people have finished on them.
     * @param selector the reads to use
     * @param planIds the plans
     * @param contactIds the people
     */
    public PW_ScreeningPipelineProgress(
        PW_ScreeningPipelineClearance.Reads selector,
        Set<Id> planIds,
        Set<Id> contactIds
    ) {
        Set<Id> courseIds = new Set<Id>();
        for (PW_Screening_Step__c step : selector.stepsWithProgress(planIds, contactIds)) {
            add(step);
            courseIds.add(step.PW_Step_Type__c == TRAINING ? step.PW_Course__c : null);
        }
        courseIds.remove(null);
        if (!courseIds.isEmpty()) {
            for (PW_Course_Enrollment__c pass : selector.passedCourses(contactIds, courseIds)) {
                finished.add(pass.PW_Contact__c + ':' + pass.PW_Course__c);
            }
        }
    }

    /**
     * The names of the plan's required steps the person has not finished, in step order.
     * @param contactId the person
     * @param planId the plan
     * @return the missing steps; empty when they finished every required step, or the plan has
     * no steps
     */
    public List<String> missingSteps(Id contactId, Id planId) {
        List<String> missing = new List<String>();
        List<PW_Screening_Step__c> steps = stepsOf.containsKey(planId)
            ? stepsOf.get(planId)
            : new List<PW_Screening_Step__c>();
        for (PW_Screening_Step__c step : steps) {
            if (step.PW_Required__c && !isDone(contactId, step)) {
                missing.add(step.Name);
            }
        }
        return missing;
    }

    /**
     * The people who have finished every required step of the plan.
     * @param planId the plan
     * @param contactIds the people to check
     * @return those who are cleared
     */
    public Set<Id> clearedOn(Id planId, Set<Id> contactIds) {
        Set<Id> cleared = new Set<Id>();
        for (Id contactId : contactIds) {
            cleared.add(missingSteps(contactId, planId).isEmpty() ? contactId : null);
        }
        cleared.remove(null);
        return cleared;
    }

    /**
     * What a plan screens for: its role's name, else its program's name.
     * @param planId the plan
     * @return the name, or null when the plan has no steps
     */
    public String scopeName(Id planId) {
        PW_Screening_Plan__c plan = stepsOf.get(planId)?.get(0)?.PW_Screening_Plan__r;
        String roleName = plan?.PW_Role__r?.Name;
        return roleName != null ? roleName : plan?.PW_Program__r?.Name;
    }

    private void add(PW_Screening_Step__c step) {
        if (!stepsOf.containsKey(step.PW_Screening_Plan__c)) {
            stepsOf.put(step.PW_Screening_Plan__c, new List<PW_Screening_Step__c>());
        }
        stepsOf.get(step.PW_Screening_Plan__c).add(step);
        for (PW_Volunteer_Screening__c progress : step.PW_Progress__r) {
            if (PW_ScreeningPipelineService.DONE.contains(progress.PW_Status__c)) {
                finished.add(progress.PW_Contact__c + ':' + step.Id);
            }
        }
    }

    private Boolean isDone(Id contactId, PW_Screening_Step__c step) {
        return finished.contains(contactId + ':' + step.Id) ||
            (step.PW_Step_Type__c == TRAINING && finished.contains(contactId + ':' + step.PW_Course__c));
    }
}
