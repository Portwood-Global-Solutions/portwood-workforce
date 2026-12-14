/**
 * The portal reads of the Pipeline part of the Screening service: the signed-in volunteer's own
 * screening steps (Screening.listMyScreeningSteps), and clearance for portal paths
 * (Screening.getClearanceAsSystem). Also the reads and saves of Screening.enrollApprovedVolunteers.
 *
 * Why without sharing and system mode: the portal calls these as the site guest user, who has no
 * object or field access by design, and who can read no Screening Progress.
 * - stepsOf: PW_GuestScreeningResource resolves the session and PW_ScreeningPipelineService checks
 *   its self scope before calling here with only that session's Contact. The one query is filtered
 *   to that Contact, and the answer carries only step names, types, statuses, and what to do next:
 *   never staff notes, reviewers, or background check results.
 * - clearance: Eligibility calls it from its portal paths with Contact Ids it already resolved from
 *   the signed-in identity. It reads only those people's Screening Progress and course passes,
 *   and answers only whether each is cleared for each role and the names of the steps still to do.
 * - enrollApproved: Intake calls it through PW_ScreeningApprovalService for people it has just
 *   approved, a coordinator's approval or the system's auto-approval. The auto-approval runs as the
 *   Automated Process user, who holds no Portwood permission set, and Intake already made the
 *   decision, so no user's access applies. It reads only the one plan, those people's progress on
 *   its steps, and their approved applications, adds only Not Started rows, and answers only a
 *   result per person.
 */
public without sharing class PW_ScreeningPipelineSystem {
    private static final Integer MAX_ROWS = 2000;
    private static final String PASSED = 'Passed';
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
     * Whether each person has finished every required step for each role, read in system mode.
     * @param contactIds the people, at most 200, already resolved from a signed-in identity
     * @param roleIds the roles, at most 50
     * @return one view per person and role, person by person
     */
    public static List<PW_ClearanceViewDto> clearance(List<Id> contactIds, List<Id> roleIds) {
        return new PW_ScreeningPipelineClearance(new ClearanceReads()).views(contactIds, roleIds);
    }

    /**
     * Puts people Intake approved on a plan, with enrollVolunteers' rules and answers, in system
     * mode.
     * @param planId the plan
     * @param contactIds the people, at most 200
     * @return one result per person, in the order given
     */
    public static List<PW_RecordResultDto> enrollApproved(Id planId, List<Id> contactIds) {
        return new PW_ScreeningPipelineEnrollment(new ApprovalStore()).enroll(planId, contactIds);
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

    /** Clearance's reads in system mode, limited to the people and roles a portal path gives. */
    private without sharing class ClearanceReads implements PW_ScreeningPipelineClearance.Reads {
        /**
         * Reads roles by Id, with their program.
         * @param roleIds the roles
         * @return the roles
         */
        public List<PW_Role__c> rolesWithProgram(Set<Id> roleIds) {
            return [SELECT PW_Program__c, Id FROM PW_Role__c WHERE Id IN :roleIds WITH SYSTEM_MODE LIMIT :MAX_ROWS];
        }

        /**
         * Reads the active plans that cover any of the roles or programs.
         * @param roleIds the roles
         * @param programIds the programs
         * @return the plans, with their role and program
         */
        public List<PW_Screening_Plan__c> activePlansFor(Set<Id> roleIds, Set<Id> programIds) {
            return [
                SELECT PW_Role__c, PW_Program__c, Id
                FROM PW_Screening_Plan__c
                WHERE (PW_Program__c IN :programIds OR PW_Role__c IN :roleIds) AND PW_Active__c = TRUE
                WITH SYSTEM_MODE
                LIMIT :MAX_ROWS
            ];
        }

        /**
         * Reads the steps of some plans in order, with the Screening Progress of the given people
         * only.
         * @param planIds the plans
         * @param contactIds the people whose progress to read
         * @return the steps, plan by plan
         */
        public List<PW_Screening_Step__c> stepsWithProgress(Set<Id> planIds, Set<Id> contactIds) {
            return [
                SELECT
                    PW_Screening_Plan__c,
                    Id,
                    Name,
                    PW_Required__c,
                    PW_Step_Type__c,
                    PW_Course__c,
                    (SELECT PW_Status__c, PW_Contact__c FROM PW_Progress__r WHERE PW_Contact__c IN :contactIds)
                FROM PW_Screening_Step__c
                WHERE PW_Screening_Plan__c IN :planIds
                WITH SYSTEM_MODE
                ORDER BY PW_Screening_Plan__c, PW_Order__c, Name
                LIMIT :MAX_ROWS
            ];
        }

        /**
         * Reads the current passes the given people have for some courses.
         * @param contactIds the people
         * @param courseIds the courses
         * @return Passed enrollments that have not expired
         */
        public List<PW_Course_Enrollment__c> passedCourses(Set<Id> contactIds, Set<Id> courseIds) {
            return [
                SELECT PW_Course__c, PW_Contact__c
                FROM PW_Course_Enrollment__c
                WHERE
                    PW_Status__c = :PASSED
                    AND PW_Contact__c IN :contactIds
                    AND PW_Course__c IN :courseIds
                    AND (PW_Expires_On__c >= TODAY
                    OR PW_Expires_On__c = NULL)
                WITH SYSTEM_MODE
                LIMIT :MAX_ROWS
            ];
        }
    }

    /** Enrollment's reads and saves for Intake's approvals, in system mode. */
    private without sharing class ApprovalStore implements PW_ScreeningPipelineEnrollment.Store {
        /**
         * Intake already decided, so no permission of the running user is checked.
         */
        public void checkAccess() {
            return;
        }

        /**
         * Reads the plans by Id, with their steps in order.
         * @param planIds the plans
         * @return the plans
         */
        public List<PW_Screening_Plan__c> readPlans(Set<Id> planIds) {
            return [
                SELECT
                    Id,
                    PW_Active__c,
                    PW_Program__c,
                    PW_Role__r.PW_Program__c,
                    (SELECT Id FROM PW_Steps__r ORDER BY PW_Order__c, Name)
                FROM PW_Screening_Plan__c
                WHERE Id IN :planIds
                WITH SYSTEM_MODE
                LIMIT :MAX_ROWS
            ];
        }

        /**
         * Reads the people's progress on the steps.
         * @param contactIds the people
         * @param stepIds the steps
         * @return the progress
         */
        public List<PW_Volunteer_Screening__c> readProgress(Set<Id> contactIds, Set<Id> stepIds) {
            return [
                SELECT PW_Contact__c
                FROM PW_Volunteer_Screening__c
                WHERE PW_Screening_Step__c IN :stepIds AND PW_Contact__c IN :contactIds
                WITH SYSTEM_MODE
                LIMIT :MAX_ROWS
            ];
        }

        /**
         * Reads the people's approved applications to the programs, newest first.
         * @param contactIds the people
         * @param programIds the programs
         * @return the applications
         */
        public List<PW_Application__c> readApplications(Set<Id> contactIds, Set<Id> programIds) {
            return [
                SELECT PW_Contact__c
                FROM PW_Application__c
                WHERE PW_Status__c = 'Approved' AND PW_Program__c IN :programIds AND PW_Contact__c IN :contactIds
                WITH SYSTEM_MODE
                ORDER BY PW_Reviewed_On__c DESC NULLS LAST, CreatedDate DESC, Id DESC
                LIMIT :MAX_ROWS
            ];
        }

        /**
         * Saves the rows in system mode.
         * @param rows the rows
         * @return one result per row
         */
        public List<Database.SaveResult> saveProgress(List<PW_Volunteer_Screening__c> rows) {
            return Database.insert(rows, false, AccessLevel.SYSTEM_MODE);
        }
    }
}
