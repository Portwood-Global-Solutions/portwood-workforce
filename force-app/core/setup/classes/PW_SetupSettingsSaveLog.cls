/**
 * How a settings save ends. Portwood Settings are custom metadata, so saving them is a background
 * deployment; its callback logs one PW_ErrorLog entry whose Context ID is the deployment Id, and
 * Setup.getSettingsSaveStatus reads that entry back.
 */
public inherited sharing class PW_SetupSettingsSaveLog {
    /** Label key for a settings save the org refused. */
    public static final String LABEL_SAVE_FAILED = 'PW_Error_Set_Save_Failed';
    /** The log entry's source. */
    public static final String SOURCE = 'PW_SetupSettingsService';
    /** States of a settings save. */
    public static final String SAVING = 'Saving';
    public static final String SAVED = 'Saved';
    public static final String FAILED = 'Failed';

    private static final Integer ID_LENGTH = 18;
    private static final Integer SHORT_ID_LENGTH = 15;

    /**
     * The log entry for a finished deployment: INFO when it saved, ERROR with the problem when not.
     * @param result the deployment result
     * @return the entry, with the deployment Id as its Context ID
     */
    public static PW_ErrorLog.Entry entryFor(Metadata.DeployResult result) {
        Boolean saved = result?.status == Metadata.DeployStatus.SUCCEEDED;
        String message = saved
            ? 'Settings deployment ' + result.id + ' saved'
            : LABEL_SAVE_FAILED +
              ': settings deployment ' +
              result?.id +
              ' ended ' +
              result?.status +
              ': ' +
              result?.errorMessage;
        return new PW_ErrorLog.Entry(SOURCE, message, saved ? PW_ErrorLog.SEVERITY_INFO : PW_ErrorLog.SEVERITY_ERROR)
            .withContext(result?.id);
    }

    /**
     * The deployment Id in both its 15 and 18 character forms, since the callback may log either.
     * @param jobId the deploymentId saveSettings answered
     * @return both forms
     */
    public static Set<String> deploymentIds(String jobId) {
        if (String.isBlank(jobId) || jobId.length() > ID_LENGTH) {
            throw PW_Exception.validation(
                PW_Exception.LABEL_VALIDATION,
                'A deployment Id of at most 18 characters is needed'
            );
        }
        Id deploymentId;
        try {
            deploymentId = Id.valueOf(jobId);
        } catch (StringException notAnId) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'Not a deployment Id');
        }
        String longForm = String.valueOf(deploymentId);
        return new Set<String>{ longForm, longForm.left(SHORT_ID_LENGTH) };
    }

    /**
     * The state a deployment's log entry shows.
     * @param entry the newest entry for the deployment, or null when there is none yet
     * @return Saving, Saved, or Failed with PW_Error_Set_Save_Failed
     */
    public static PW_SettingsSaveStatusDto statusOf(PW_Error_Log__c entry) {
        PW_SettingsSaveStatusDto status = new PW_SettingsSaveStatusDto();
        if (entry == null) {
            status.state = SAVING;
        } else if (entry.PW_Severity__c == PW_ErrorLog.SEVERITY_INFO) {
            status.state = SAVED;
        } else {
            status.state = FAILED;
            status.messageKey = LABEL_SAVE_FAILED;
        }
        return status;
    }
}
