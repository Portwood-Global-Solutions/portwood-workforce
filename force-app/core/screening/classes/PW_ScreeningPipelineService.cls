/**
 * The Pipeline part of the Screening service: screening plans and their ordered steps, the board,
 * putting people on a plan, step decisions, interviews, and clearance. Each staff operation hands
 * its work to a helper (Plans, Board, Enrollment, Decisions, Clearance), which reads through
 * PW_ScreeningPipelineSelector and writes in user mode. The portal read checks the identity here,
 * then reads through PW_ScreeningPipelineSystem, limited to the volunteer's own progress.
 *
 * Putting someone on a plan never starts a background check: a Safety Officer starts it from the
 * Background Checks screen. Only a Safety Officer or an admin, the people who may edit Background
 * Checks, can decide a Background Check step. A step counts as done when it is Passed or Waived,
 * or, for a Training step with a course, when the person has a current pass of that course.
 */
public with sharing class PW_ScreeningPipelineService implements PW_IScreeningPipelineService {
    /** The most records one bulk call takes. */
    public static final Integer MAX_ITEMS = 200;
    /** The most roles one clearance call takes. */
    public static final Integer MAX_ROLES = 50;
    /** The email a person gets when an interview is booked. */
    public static final String TEMPLATE_INTERVIEW = 'PW_Interview_Booked';
    /** The email a person gets when they pass every required step of a plan. */
    public static final String TEMPLATE_CLEARED = 'PW_Screening_Cleared';
    /** The label for a record that is gone or hidden. */
    public static final String LABEL_NOT_FOUND = 'PW_Error_Not_Found';
    /** Statuses that finish a step. */
    public static final Set<String> DONE = new Set<String>{ 'Passed', 'Waived' };

    private static final String LABEL_TOO_MANY = 'PW_Error_Too_Many';

    private final PW_ScreeningPipelineSelector selector;

    /**
     * Builds the service. Touches no data.
     */
    public PW_ScreeningPipelineService() {
        this.selector = new PW_ScreeningPipelineSelector();
    }

    /**
     * Saves a plan and its steps. Steps keep their Ids when saved again; steps left out of the
     * draft are removed.
     * @param draft the plan and its steps
     * @return the saved plan, with a planId and a stepId for each step, in step order
     */
    public PW_ScreeningPlanDraftDto savePlan(PW_ScreeningPlanDraftDto draft) {
        return new PW_ScreeningPipelinePlans(selector).save(draft);
    }

    /**
     * Lists every plan with its program or role, its step count, and how many people are in
     * progress. Inactive plans come last.
     * @return one view per plan
     */
    public List<PW_ScreeningPlanViewDto> listPlans() {
        return new PW_ScreeningPipelinePlans(selector).views();
    }

    /**
     * The board for one plan: a column per step, and a card for each person on the first step
     * they have not finished. People who finished every step are not on the board.
     * @param planId the plan
     * @return the columns in step order
     */
    public List<PW_ScreeningBoardColumnDto> getBoard(Id planId) {
        return new PW_ScreeningPipelineBoard(selector).columns(planId);
    }

    /**
     * Puts people on a plan: one Not Started Screening Progress per step, linked to their latest
     * approved application to the plan's program. Someone already on the plan fails only their own
     * row. It never starts a background check.
     * @param planId the plan
     * @param contactIds the people, at most 200
     * @return one result per person, in the order given
     */
    public List<PW_RecordResultDto> enrollVolunteers(Id planId, List<Id> contactIds) {
        return new PW_ScreeningPipelineEnrollment(selector).enroll(planId, contactIds);
    }

    /**
     * Passes, fails, or waives people on their steps, and emails anyone who has now finished
     * every required step of the plan (from PW_ScreeningClearedJob, after the decisions are saved).
     * @param decision the Screening Progress records, the new status, and an optional note
     * @return the updated cards, in the order given
     */
    public List<PW_ScreeningCardDto> decideSteps(PW_StepDecisionDto decision) {
        return new PW_ScreeningPipelineDecisions(selector).decide(decision);
    }

    /**
     * Books an interview: saves when, how long, and where, moves the step to In Progress, and
     * emails the person with a calendar file.
     * @param request the Screening Progress of an Interview step, and the time, length, and place
     * @return the person's card
     */
    public PW_ScreeningCardDto scheduleInterview(PW_InterviewRequestDto request) {
        return new PW_ScreeningPipelineDecisions(selector).book(request);
    }

    /**
     * Whether each person has finished every required step for each role.
     * @param contactIds the people, at most 200
     * @param roleIds the roles, at most 50
     * @return one view per person and role
     */
    public List<PW_ClearanceViewDto> getClearance(List<Id> contactIds, List<Id> roleIds) {
        return new PW_ScreeningPipelineClearance(selector).views(contactIds, roleIds);
    }

    /**
     * Whether each person has finished every required step for each role, read in system mode
     * for portal paths, where the site guest can read no Screening Progress. Eligibility calls it
     * only with Contact Ids it resolved from the signed-in identity; staff paths use getClearance.
     * @param contactIds the people, at most 200
     * @param roleIds the roles, at most 50
     * @return one view per person and role
     */
    public List<PW_ClearanceViewDto> getClearanceAsSystem(List<Id> contactIds, List<Id> roleIds) {
        return PW_ScreeningPipelineSystem.clearance(contactIds, roleIds);
    }

    /**
     * The signed-in volunteer's own screening steps.
     * @param identity the resolved portal identity; it must have the self scope
     * @return their steps, plan by plan, in step order
     */
    public List<PW_MyScreeningStepDto> listMyScreeningSteps(PW_Identity identity) {
        if (identity?.hasScope(PW_Identity.SCOPE_SELF) != true) {
            throw PW_Exception.notAuthorized('No signed-in volunteer');
        }
        return PW_ScreeningPipelineSystem.stepsOf(identity.contactId);
    }

    /**
     * Refuses a call with too many items.
     * @param count how many were given
     * @param most how many are allowed
     */
    public static void requireAtMost(Integer count, Integer most) {
        if (count > most) {
            throw PW_Exception.validation(LABEL_TOO_MANY, 'More than ' + most + ' at once');
        }
    }

    /**
     * The refusal for a staff member whose access does not allow the change.
     * @return the exception to throw
     */
    public static PW_Exception noAccess() {
        return PW_Exception.notAuthorized('The user has no access to this part of Screening');
    }

    /**
     * The refusal for input that fails a check.
     * @return the exception to throw
     */
    public static PW_Exception invalid() {
        return PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'The input failed a check');
    }

    /**
     * The board card for a person's Screening Progress.
     * @param progress the record, with its Contact and reviewer names
     * @param since when the person reached the step; null means when the record was made
     * @return the card
     */
    public static PW_ScreeningCardDto toCard(PW_Volunteer_Screening__c progress, Date since) {
        PW_ScreeningCardDto card = new PW_ScreeningCardDto();
        card.volunteerScreeningId = progress.Id;
        card.contactId = progress.PW_Contact__c;
        card.contactName = progress.PW_Contact__r?.Name;
        card.stepId = progress.PW_Screening_Step__c;
        card.status = progress.PW_Status__c;
        Date start = since == null ? progress.CreatedDate.date() : since;
        card.daysInStep = Math.max(0, start.daysBetween(Date.today()));
        card.reviewerName = progress.PW_Reviewer__r?.Name;
        return card;
    }
}
