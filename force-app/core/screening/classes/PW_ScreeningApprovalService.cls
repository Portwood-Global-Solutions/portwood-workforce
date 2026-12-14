/**
 * Screening.enrollApprovedVolunteers: puts the people Intake approved on a screening plan, with the
 * same rules and answers as enrollVolunteers (PW_ScreeningPipelineEnrollment), but read and saved
 * in system mode through PW_ScreeningPipelineSystem, checking no permission of the running user.
 * Intake already decided, and its auto-approval runs as the Automated Process user, who holds no
 * Portwood permission set. The Console keeps enrollVolunteers in user mode.
 */
public with sharing class PW_ScreeningApprovalService implements PW_IScreeningApprovalService {
    /**
     * Puts approved people on a plan.
     * @param planId the plan
     * @param contactIds the people, at most 200
     * @return one result per person, in the order given: success, PW_Error_Scr_Already_Enrolled,
     * PW_Error_Not_Found, or PW_Error_Validation
     */
    public List<PW_RecordResultDto> enrollApprovedVolunteers(Id planId, List<Id> contactIds) {
        return PW_ScreeningPipelineSystem.enrollApproved(planId, contactIds);
    }
}
