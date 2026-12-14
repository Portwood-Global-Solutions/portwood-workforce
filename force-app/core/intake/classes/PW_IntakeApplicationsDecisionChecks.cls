/**
 * The checks on a decision before anything changes, and the per-application refusals: an
 * application already decided, or an approval of someone whose Volunteer Status is Do Not Place.
 * Shared by the reviewer's decisions and the system's auto-approvals.
 */
public inherited sharing class PW_IntakeApplicationsDecisionChecks {
    /** The most applications one call decides. */
    public static final Integer MAX_ITEMS = 200;
    /** The answer for an application already decided. */
    public static final String ALREADY_DECIDED = 'PW_Error_Int_Already_Decided';
    /** The answer for approving someone marked Do Not Place. */
    public static final String DO_NOT_PLACE = 'PW_Error_Int_Do_Not_Place';
    private static final Set<String> OUTCOMES = new Set<String>{
        PW_IntakeApplicationsFollowUp.APPROVED,
        PW_IntakeApplicationsFollowUp.WAITLISTED,
        PW_IntakeApplicationsFollowUp.DECLINED
    };
    private static final Set<String> OPEN = new Set<String>{
        'Submitted',
        'In Review',
        PW_IntakeApplicationsFollowUp.WAITLISTED
    };
    private static final Integer MAX_NOTE = 1000;

    /**
     * Refuses a decision that is malformed, too big, or a decline with no reason.
     * @param decision the decision
     */
    public static void check(PW_ReviewDecisionDto decision) {
        Boolean listed = decision?.applicationIds != null && !decision.applicationIds.isEmpty();
        Boolean known = listed && OUTCOMES.contains(decision.outcome) && !decision.applicationIds.contains(null);
        if (!known || (decision.note != null && decision.note.length() > MAX_NOTE)) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'The decision failed a check');
        }
        checkCount(decision.applicationIds);
        if (decision.outcome == PW_IntakeApplicationsFollowUp.DECLINED && String.isBlank(decision.note)) {
            throw PW_Exception.validation('PW_Error_Int_Needs_Reason', 'A decline needs a note');
        }
    }

    /**
     * Refuses more than 200 applications in one call.
     * @param applicationIds the applications
     */
    public static void checkCount(List<Id> applicationIds) {
        if (applicationIds.size() > MAX_ITEMS) {
            throw PW_Exception.validation('PW_Error_Too_Many', 'At most 200 applications at once');
        }
    }

    /**
     * Why one application may not take this outcome, or null when it may.
     * @param application the application, with its Contact's Volunteer Status
     * @param outcome Approved, Waitlisted, or Declined
     * @return the error key, or null
     */
    public static String refusalFor(PW_Application__c application, String outcome) {
        if (!OPEN.contains(application.PW_Status__c) || application.PW_Status__c == outcome) {
            return ALREADY_DECIDED;
        }
        Boolean doNotPlace =
            application.PW_Contact__r?.PW_Volunteer_Status__c == PW_IntakeApplicationsFollowUp.DO_NOT_PLACE;
        return doNotPlace && outcome == PW_IntakeApplicationsFollowUp.APPROVED ? DO_NOT_PLACE : null;
    }
}
