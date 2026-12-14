/**
 * Intake.autoApproveApplications: applications on a form with Auto-Approve checked are approved
 * with no reviewer, as a reviewer's approval would be (Volunteer Status Active, the program's
 * screening plan, and the welcome email with a sign-in link, all through
 * PW_IntakeApplicationsFollowUp). A Do Not Place person's application stays Submitted and sends
 * nothing; an application no longer Submitted is left alone; applications on other forms are
 * left for a reviewer with PW_Error_Int_Not_Auto_Approve. While Sender Address is blank nothing is
 * approved: each answers PW_Error_Int_No_Sender. An application flagged Possible Duplicate is left
 * for a coordinator with PW_Error_Int_Possible_Duplicate (A41). PW_ApplicationSubmittedHandler calls this as the
 * Automated Process user, so the reads and writes run through PW_IntakeAutoApproveSystem.
 */
public with sharing class PW_IntakeAutoApproveService implements PW_IIntakeAutoApproveService {
    /**
     * Approves the applications on Auto-Approve forms.
     * @param applicationIds at most 200 applications
     * @return one result per Id, in order: success, PW_Error_Int_Do_Not_Place,
     * PW_Error_Int_Already_Decided, PW_Error_Int_Not_Auto_Approve, PW_Error_Int_No_Sender, PW_Error_Int_Possible_Duplicate, or
     * PW_Error_Not_Found
     */
    public List<PW_RecordResultDto> autoApproveApplications(List<Id> applicationIds) {
        if (applicationIds == null || applicationIds.contains(null)) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'List the applications to approve');
        }
        PW_IntakeApplicationsDecisionChecks.checkCount(applicationIds);
        return PW_IntakeAutoApproveSystem.approve(applicationIds);
    }
}
