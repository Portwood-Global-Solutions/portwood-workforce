/**
 * The reads and writes of Intake.autoApproveApplications.
 *
 * Why system mode and without sharing: the approvals run from the trigger on Application
 * Submitted events, as the Automated Process user, who holds no Portwood permission set and owns
 * none of the records. No person is deciding, so there is no user whose access should limit what
 * is read or saved. This class approves only applications still Submitted on a form with
 * Auto-Approve checked, never a Do Not Place person, and records no reviewer. Only
 * PW_IntakeAutoApproveService calls it.
 *
 * A41: an application flagged Possible Duplicate stays Submitted for a coordinator, sends
 * nothing, and answers PW_Error_Int_Possible_Duplicate.
 *
 * A39: while Sender Address (PW_Sender_Email__c) is blank it approves nothing, because mail from
 * the Automated Process user's own address may not arrive; each application answers
 * PW_Error_Int_No_Sender, and PW_ErrorLog gets one entry a day about it. It reads that day's entry
 * first, in system mode, only to avoid writing a second one.
 */
public without sharing class PW_IntakeAutoApproveSystem {
    private static final String SUBMITTED = 'Submitted';
    private static final String NOT_FOUND = 'PW_Error_Not_Found';
    /** The answer for an application on a form without Auto-Approve. */
    public static final String NOT_AUTO_APPROVE = 'PW_Error_Int_Not_Auto_Approve';
    /** The answer for an application flagged Possible Duplicate (A41, A44). */
    public static final String POSSIBLE_DUPLICATE = 'PW_Error_Int_Possible_Duplicate';
    /** The answer while Sender Address is blank. */
    public static final String NO_SENDER = 'PW_Error_Int_No_Sender';
    /** Where the missing Sender Address is logged. */
    public static final String LOG_SOURCE = 'PW_IntakeAutoApproveSystem';
    private static final String SETTINGS_RECORD = 'Default';
    /** Stands in for Sender Address in tests; null reads Portwood Settings. */
    @TestVisible
    private static String senderOverride;
    private static Boolean loggedSender = false;

    /**
     * Approves each application on an Auto-Approve form that may be approved.
     * @param applicationIds the applications
     * @return one result per Id, in order
     */
    public static List<PW_RecordResultDto> approve(List<Id> applicationIds) {
        Map<Id, PW_RecordResultDto> resultById = new Map<Id, PW_RecordResultDto>();
        List<PW_Application__c> approving = approvable(new Set<Id>(applicationIds), resultById);
        PW_IntakeApplicationsFollowUp followUp = new PW_IntakeApplicationsFollowUp(
            PW_IntakeApplicationsFollowUp.APPROVED,
            null,
            new SystemStore()
        );
        followUp.run(saveDecisions(approving, followUp, resultById));
        List<PW_RecordResultDto> results = new List<PW_RecordResultDto>();
        for (Id applicationId : applicationIds) {
            PW_RecordResultDto found = resultById.get(applicationId);
            results.add(found == null ? result(applicationId, false, NOT_FOUND) : found);
        }
        return results;
    }

    // Reads and locks the applications; answers each one that must wait and returns the rest.
    private static List<PW_Application__c> approvable(Set<Id> asked, Map<Id, PW_RecordResultDto> resultById) {
        List<PW_Application__c> approving = new List<PW_Application__c>();
        Boolean hasSender = String.isNotBlank(senderAddress());
        Boolean waitedForSender = false;
        for (PW_Application__c application : [
            SELECT
                Id,
                PW_Status__c,
                PW_Contact__c,
                PW_Contact__r.PW_Volunteer_Status__c,
                PW_Program__c,
                PW_Program__r.Name,
                PW_Intake_Form__r.Name,
                PW_Intake_Form__r.PW_Auto_Approve__c,
                PW_Possible_Duplicate__c
            FROM PW_Application__c
            WHERE Id IN :asked
            WITH SYSTEM_MODE
            FOR UPDATE
        ]) {
            String refusal = refusalFor(application, hasSender);
            waitedForSender = waitedForSender || refusal == NO_SENDER;
            if (refusal == null) {
                approving.add(application);
            } else {
                resultById.put(application.Id, result(application.Id, false, refusal));
            }
        }
        if (waitedForSender) {
            logMissingSender();
        }
        return approving;
    }

    // Saves the approvals; returns the applications whose approval was saved.
    private static List<PW_Application__c> saveDecisions(
        List<PW_Application__c> approving,
        PW_IntakeApplicationsFollowUp followUp,
        Map<Id, PW_RecordResultDto> resultById
    ) {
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
        return approved;
    }

    // Why an application waits for a reviewer, or null when it may be approved now.
    private static String refusalFor(PW_Application__c application, Boolean hasSender) {
        if (application.PW_Status__c != SUBMITTED) {
            return PW_IntakeApplicationsDecisionChecks.ALREADY_DECIDED;
        }
        if (application.PW_Intake_Form__r?.PW_Auto_Approve__c != true) {
            return NOT_AUTO_APPROVE;
        }
        // A41 (RT-30): a possible duplicate waits for a coordinator, so no welcome email goes to a
        // Contact a duplicate rule chose.
        if (application.PW_Possible_Duplicate__c) {
            return POSSIBLE_DUPLICATE;
        }
        return hasSender
            ? PW_IntakeApplicationsDecisionChecks.refusalFor(application, PW_IntakeApplicationsFollowUp.APPROVED)
            : NO_SENDER;
    }

    private static String senderAddress() {
        return senderOverride ?? PW_Settings__mdt.getInstance(SETTINGS_RECORD)?.PW_Sender_Email__c;
    }

    // One entry a day, so a busy Apply page does not fill the log.
    private static void logMissingSender() {
        Integer today = [
            SELECT COUNT()
            FROM PW_Error_Log__c
            WHERE PW_Source__c = :LOG_SOURCE AND CreatedDate = TODAY
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        if (today == 0 && !loggedSender) {
            loggedSender = true;
            PW_ErrorLog.log(
                LOG_SOURCE,
                'Forms with Auto-Approve wait for a reviewer until Sender Address is set in Portwood Settings.',
                PW_ErrorLog.SEVERITY_WARNING
            );
        }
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
