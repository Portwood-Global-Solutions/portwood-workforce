/**
 * The reads and writes of Intake.autoApproveApplications.
 *
 * Why system mode and without sharing: the approvals run from the trigger on Application
 * Submitted events, as the Automated Process user, who holds no Portwood permission set and owns
 * none of the records. No person is deciding, so there is no user whose access should limit what
 * is read or saved. This class approves only applications still Submitted on a form with
 * Auto-Approve checked, never a Do Not Place person, and records no reviewer. Only
 * PW_IntakeAutoApproveService calls it.
 */
public without sharing class PW_IntakeAutoApproveSystem {
    private static final String SUBMITTED = 'Submitted';
    private static final String NOT_FOUND = 'PW_Error_Not_Found';

    /**
     * Approves each application on an Auto-Approve form that may be approved.
     * @param applicationIds the applications
     * @return one result per Id, in order
     */
    public static List<PW_RecordResultDto> approve(List<Id> applicationIds) {
        Set<Id> asked = new Set<Id>(applicationIds);
        Map<Id, PW_RecordResultDto> resultById = new Map<Id, PW_RecordResultDto>();
        List<PW_Application__c> approving = new List<PW_Application__c>();
        for (PW_Application__c application : [
            SELECT
                Id,
                PW_Status__c,
                PW_Contact__c,
                PW_Contact__r.PW_Volunteer_Status__c,
                PW_Program__c,
                PW_Program__r.Name,
                PW_Intake_Form__r.Name,
                PW_Intake_Form__r.PW_Auto_Approve__c
            FROM PW_Application__c
            WHERE Id IN :asked
            WITH SYSTEM_MODE
            FOR UPDATE
        ]) {
            String refusal = refusalFor(application);
            if (refusal == null) {
                approving.add(application);
            } else {
                resultById.put(application.Id, result(application.Id, false, refusal));
            }
        }
        PW_IntakeApplicationsFollowUp followUp = new PW_IntakeApplicationsFollowUp(
            PW_IntakeApplicationsFollowUp.APPROVED,
            null,
            new SystemStore()
        );
        List<PW_Application__c> changes = new List<PW_Application__c>();
        for (PW_Application__c application : approving) {
            changes.add(followUp.decided(application));
        }
        List<Database.SaveResult> saved = Database.update(changes, false, AccessLevel.SYSTEM_MODE);
        List<PW_Application__c> approved = new List<PW_Application__c>();
        for (Integer i = 0; i < saved.size(); i++) {
            Boolean ok = saved[i].isSuccess();
            resultById.put(changes[i].Id, result(changes[i].Id, ok, ok ? null : PW_Exception.LABEL_UNEXPECTED));
            if (ok) {
                approved.add(approving[i]);
            }
        }
        followUp.run(approved);
        List<PW_RecordResultDto> results = new List<PW_RecordResultDto>();
        for (Id applicationId : applicationIds) {
            PW_RecordResultDto found = resultById.get(applicationId);
            results.add(found == null ? result(applicationId, false, NOT_FOUND) : found);
        }
        return results;
    }

    // An application on a form without Auto-Approve is skipped: it fails with no key and waits
    // for a reviewer.
    private static String refusalFor(PW_Application__c application) {
        if (application.PW_Status__c != SUBMITTED) {
            return PW_IntakeApplicationsDecisionChecks.ALREADY_DECIDED;
        }
        return application.PW_Intake_Form__r?.PW_Auto_Approve__c == true
            ? PW_IntakeApplicationsDecisionChecks.refusalFor(application, PW_IntakeApplicationsFollowUp.APPROVED)
            : '';
    }

    private static PW_RecordResultDto result(Id recordId, Boolean success, String errorKey) {
        PW_RecordResultDto result = new PW_RecordResultDto();
        result.recordId = recordId;
        result.success = success;
        result.errorKey = String.isBlank(errorKey) ? null : errorKey;
        return result;
    }

    /**
     * The follow-up's reads and Contact writes for an auto-approval: in system mode, with no
     * reviewer.
     */
    private without sharing class SystemStore implements PW_IntakeApplicationsFollowUp.Store {
        /**
         * The active screening plans with no role for these programs, oldest first.
         * @param programIds the programs
         * @return the plans
         */
        public List<PW_Screening_Plan__c> programPlans(Set<Id> programIds) {
            return [
                SELECT Id, PW_Program__c
                FROM PW_Screening_Plan__c
                WHERE PW_Program__c IN :programIds AND PW_Role__c = NULL AND PW_Active__c = TRUE
                WITH SYSTEM_MODE
                ORDER BY CreatedDate ASC, Id ASC
            ];
        }

        /**
         * Saves the people made Active; a row that fails is left as it was.
         * @param people the Contacts with their new Volunteer Status
         */
        public void activate(List<Contact> people) {
            Database.update(people, false, AccessLevel.SYSTEM_MODE);
        }

        /**
         * No one reviewed an auto-approval.
         * @return null
         */
        public Id reviewerId() {
            return null;
        }
    }
}
