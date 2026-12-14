/**
 * Handles PW_Application_Submitted__e: hands the applications that just came in, from the Apply
 * page or on paper, to Intake.autoApproveApplications, at most 200 per run. It sets a resume
 * checkpoint after the last event it took, so the rest of a larger batch arrives in a new run.
 * A failure is logged and does not stop later events.
 */
public inherited sharing class PW_ApplicationSubmittedHandler extends PW_TriggerHandler {
    /** The most applications one run hands on. */
    public static final Integer CHUNK = 200;
    private static final String LOG_SOURCE = 'PW_ApplicationSubmittedHandler';

    /**
     * Approves the delivered events' applications on Auto-Approve forms.
     * @param records the delivered PW_Application_Submitted__e events
     */
    protected override void afterInsert(List<SObject> records) {
        Set<Id> applicationIds = new Set<Id>();
        for (PW_Application_Submitted__e event : (List<PW_Application_Submitted__e>) records) {
            if (applicationIds.size() == CHUNK) {
                break;
            }
            Id applicationId = applicationIdOf(event.PW_Record_Id__c);
            if (applicationId != null) {
                applicationIds.add(applicationId);
            }
            EventBus.TriggerContext.currentContext().setResumeCheckpoint(event.ReplayId);
        }
        if (applicationIds.isEmpty()) {
            return;
        }
        try {
            PW_IntakeServices.autoApprove().autoApproveApplications(new List<Id>(applicationIds));
        } catch (Exception error) {
            PW_ErrorLog.log(LOG_SOURCE, error);
        }
    }

    private static Id applicationIdOf(String value) {
        try {
            Id recordId = Id.valueOf(value);
            return recordId.getSObjectType() == PW_Application__c.SObjectType ? recordId : null;
        } catch (Exception error) {
            return null;
        }
    }
}
