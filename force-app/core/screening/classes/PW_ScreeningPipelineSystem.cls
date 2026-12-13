/**
 * The portal read of the Pipeline part of the Screening service: the signed-in volunteer's own
 * screening steps (Screening.listMyScreeningSteps).
 *
 * Why without sharing and system mode: the portal calls it as the site guest user, who has no
 * object or field access by design. PW_GuestScreeningResource resolves the session and
 * PW_ScreeningPipelineService checks its self scope before calling here with only that session's
 * Contact. The one query is filtered to that Contact, and the answer carries only step names,
 * types, statuses, and what to do next: never staff notes, reviewers, or background check results.
 */
public without sharing class PW_ScreeningPipelineSystem {
    private static final Integer MAX_ROWS = 2000;
    private static final Set<String> DONE = new Set<String>{ 'Passed', 'Waived' };
    // What the portal asks the volunteer to do next on a step that is not done, by step type.
    private static final Map<String, String> ACTION_OF_TYPE = new Map<String, String>{
        'Interview' => 'attendInterview',
        'Reference' => 'shareReferences',
        'Background Check' => 'waitForBackgroundCheck',
        'Training' => 'takeCourse',
        'Orientation' => 'attendOrientation',
        'Document Upload' => 'uploadDocument'
    };
    private static final String ACTION_ASK_STAFF = 'askStaff';

    /**
     * The volunteer's screening steps, plan by plan, in step order.
     * @param contactId the signed-in volunteer, from the resolved identity
     * @return their steps; empty when they are on no plan
     */
    public static List<PW_MyScreeningStepDto> stepsOf(Id contactId) {
        List<PW_MyScreeningStepDto> steps = new List<PW_MyScreeningStepDto>();
        for (PW_Volunteer_Screening__c progress : [
            SELECT PW_Status__c, PW_Screening_Step__r.Name, PW_Screening_Step__r.PW_Step_Type__c
            FROM PW_Volunteer_Screening__c
            WHERE PW_Contact__c = :contactId
            WITH SYSTEM_MODE
            ORDER BY PW_Screening_Step__r.PW_Screening_Plan__r.Name, PW_Screening_Step__r.PW_Order__c, Id
            LIMIT :MAX_ROWS
        ]) {
            PW_MyScreeningStepDto step = new PW_MyScreeningStepDto();
            step.stepName = progress.PW_Screening_Step__r.Name;
            step.stepType = progress.PW_Screening_Step__r.PW_Step_Type__c;
            step.status = progress.PW_Status__c;
            step.actionKey = actionKeyOf(step.stepType, step.status);
            steps.add(step);
        }
        return steps;
    }

    /**
     * What the volunteer does next on a step: nothing when it is done, ask staff when it failed,
     * else the step type's own action.
     * @param stepType the step type
     * @param status the volunteer's status on the step
     * @return the action key, or null when the step is done
     */
    @TestVisible
    private static String actionKeyOf(String stepType, String status) {
        if (DONE.contains(status)) {
            return null;
        }
        return status == 'Failed' ? ACTION_ASK_STAFF : ACTION_OF_TYPE.get(stepType);
    }
}
