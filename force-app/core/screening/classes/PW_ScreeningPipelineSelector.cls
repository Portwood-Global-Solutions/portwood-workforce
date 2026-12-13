/**
 * Every staff query for the Pipeline part of the Screening service: plans and their steps, each
 * person's Screening Progress, approved applications, roles, and passed courses. Queries run in
 * user mode with bind variables, so staff read only what their access allows.
 */
public inherited sharing class PW_ScreeningPipelineSelector implements PW_ScreeningPipelineClearance.Reads {
    /** The most plans the plan list shows at once, and the most steps one clearance reads. */
    @TestVisible
    private static final Integer MAX_PLANS = 2000;
    /** The most Screening Progress records one board reads. */
    @TestVisible
    private static final Integer MAX_BOARD_ROWS = 5000;
    /** Statuses that count a person as still in progress on a plan. */
    public static final List<String> OPEN_STATUSES = new List<String>{ 'Not Started', 'In Progress' };

    /**
     * Reads plans by Id, with their steps in order.
     * @param planIds the plans
     * @return the plans the running user can see
     */
    public List<PW_Screening_Plan__c> plansWithSteps(Set<Id> planIds) {
        return [
            SELECT
                Id,
                Name,
                PW_Active__c,
                PW_Program__c,
                PW_Program__r.Name,
                PW_Role__c,
                PW_Role__r.Name,
                PW_Role__r.PW_Program__c,
                (
                    SELECT Id, Name, PW_Step_Type__c, PW_Order__c, PW_Required__c, PW_Course__c
                    FROM PW_Steps__r
                    ORDER BY PW_Order__c, Name
                )
            FROM PW_Screening_Plan__c
            WHERE Id IN :planIds
            WITH USER_MODE
        ];
    }

    /**
     * Reads every plan, active plans first, then by name, with their steps in order.
     * @return the plans the running user can see
     */
    public List<PW_Screening_Plan__c> allPlansWithSteps() {
        return [
            SELECT
                Id,
                Name,
                PW_Active__c,
                PW_Program__c,
                PW_Program__r.Name,
                PW_Role__c,
                PW_Role__r.Name,
                (SELECT Id FROM PW_Steps__r)
            FROM PW_Screening_Plan__c
            WITH USER_MODE
            ORDER BY PW_Active__c DESC, Name, Id
            LIMIT :MAX_PLANS
        ];
    }

    /**
     * Reads the active plans that cover any of the roles or programs.
     * @param roleIds the roles
     * @param programIds the programs
     * @return the plans the running user can see, with their role and program
     */
    public List<PW_Screening_Plan__c> activePlansFor(Set<Id> roleIds, Set<Id> programIds) {
        return [
            SELECT Id, PW_Program__c, PW_Role__c
            FROM PW_Screening_Plan__c
            WHERE PW_Active__c = TRUE AND (PW_Role__c IN :roleIds OR PW_Program__c IN :programIds)
            WITH USER_MODE
            LIMIT :MAX_PLANS
        ];
    }

    /**
     * Reads the steps of some plans in order, with each step's plan, and the Screening Progress
     * of some people on each step.
     * @param planIds the plans
     * @param contactIds the people whose progress to read
     * @return the steps the running user can see, plan by plan
     */
    public List<PW_Screening_Step__c> stepsWithProgress(Set<Id> planIds, Set<Id> contactIds) {
        return [
            SELECT
                Id,
                Name,
                PW_Step_Type__c,
                PW_Required__c,
                PW_Course__c,
                PW_Screening_Plan__c,
                PW_Screening_Plan__r.PW_Role__r.Name,
                PW_Screening_Plan__r.PW_Program__r.Name,
                (SELECT PW_Contact__c, PW_Status__c FROM PW_Progress__r WHERE PW_Contact__c IN :contactIds)
            FROM PW_Screening_Step__c
            WHERE PW_Screening_Plan__c IN :planIds
            WITH USER_MODE
            ORDER BY PW_Screening_Plan__c, PW_Order__c, Name
            LIMIT :MAX_PLANS
        ];
    }

    /**
     * Counts the people still in progress on each plan: those with a step Not Started or In
     * Progress.
     * @param planIds the plans
     * @return the count by plan Id, 0 for a plan with nobody in progress
     */
    public Map<Id, Integer> countInProgress(Set<Id> planIds) {
        Map<Id, Integer> counts = new Map<Id, Integer>();
        for (Id planId : planIds) {
            counts.put(planId, 0);
        }
        for (AggregateResult row : [
            SELECT PW_Screening_Step__r.PW_Screening_Plan__c plan, COUNT_DISTINCT(PW_Contact__c) people
            FROM PW_Volunteer_Screening__c
            WHERE PW_Screening_Step__r.PW_Screening_Plan__c IN :planIds AND PW_Status__c IN :OPEN_STATUSES
            WITH USER_MODE
            GROUP BY PW_Screening_Step__r.PW_Screening_Plan__c
        ]) {
            counts.put((Id) row.get('plan'), (Integer) row.get('people'));
        }
        return counts;
    }

    /**
     * Reads everyone's Screening Progress on the steps, for the board.
     * @param stepIds the steps of one plan
     * @return the progress the running user can see, by person
     */
    public List<PW_Volunteer_Screening__c> progressOnSteps(Set<Id> stepIds) {
        return [
            SELECT
                Id,
                PW_Contact__c,
                PW_Contact__r.Name,
                PW_Screening_Step__c,
                PW_Status__c,
                PW_Completed_On__c,
                PW_Reviewer__r.Name,
                CreatedDate
            FROM PW_Volunteer_Screening__c
            WHERE PW_Screening_Step__c IN :stepIds
            WITH USER_MODE
            ORDER BY PW_Contact__r.Name, PW_Contact__c, Id
            LIMIT :MAX_BOARD_ROWS
        ];
    }

    /**
     * Reads the Screening Progress some people have on some steps.
     * @param contactIds the people
     * @param stepIds the steps
     * @return the progress the running user can see
     */
    public List<PW_Volunteer_Screening__c> progressOf(Set<Id> contactIds, Set<Id> stepIds) {
        return [
            SELECT Id, PW_Contact__c, PW_Screening_Step__c, PW_Status__c
            FROM PW_Volunteer_Screening__c
            WHERE PW_Contact__c IN :contactIds AND PW_Screening_Step__c IN :stepIds
            WITH USER_MODE
        ];
    }

    /**
     * Reads Screening Progress by Id, with its step, plan, person, and reviewer.
     * @param progressIds the Screening Progress records
     * @return the records the running user can see
     */
    public List<PW_Volunteer_Screening__c> progressByIds(Set<Id> progressIds) {
        return [
            SELECT
                Id,
                PW_Contact__c,
                PW_Contact__r.Name,
                PW_Screening_Step__c,
                PW_Screening_Step__r.PW_Step_Type__c,
                PW_Screening_Step__r.PW_Screening_Plan__c,
                PW_Screening_Step__r.PW_Screening_Plan__r.Name,
                PW_Status__c,
                PW_Reviewer__r.Name,
                CreatedDate
            FROM PW_Volunteer_Screening__c
            WHERE Id IN :progressIds
            WITH USER_MODE
        ];
    }

    /**
     * Reads the approved applications of some people to some programs, newest decision first.
     * @param contactIds the people
     * @param programIds the programs
     * @return the applications the running user can see
     */
    public List<PW_Application__c> approvedApplications(Set<Id> contactIds, Set<Id> programIds) {
        return [
            SELECT Id, PW_Contact__c
            FROM PW_Application__c
            WHERE PW_Contact__c IN :contactIds AND PW_Program__c IN :programIds AND PW_Status__c = 'Approved'
            WITH USER_MODE
            ORDER BY PW_Reviewed_On__c DESC NULLS LAST, CreatedDate DESC, Id DESC
        ];
    }

    /**
     * Reads roles by Id, with their program.
     * @param roleIds the roles
     * @return the roles the running user can see
     */
    public List<PW_Role__c> rolesWithProgram(Set<Id> roleIds) {
        return [SELECT Id, PW_Program__c FROM PW_Role__c WHERE Id IN :roleIds WITH USER_MODE];
    }

    /**
     * Reads the current passes some people have for some courses.
     * @param contactIds the people
     * @param courseIds the courses
     * @return Passed enrollments that have not expired
     */
    public List<PW_Course_Enrollment__c> passedCourses(Set<Id> contactIds, Set<Id> courseIds) {
        return [
            SELECT PW_Contact__c, PW_Course__c
            FROM PW_Course_Enrollment__c
            WHERE
                PW_Contact__c IN :contactIds
                AND PW_Course__c IN :courseIds
                AND PW_Status__c = 'Passed'
                AND (PW_Expires_On__c = NULL
                OR PW_Expires_On__c >= TODAY)
            WITH USER_MODE
        ];
    }
}
