/**
 * Tests for how a settings save ends: Setup.getSettingsSaveStatus and the deployment callback's
 * log entry (SET-012).
 */
@IsTest(
    testFor='ApexClass:PW_SetupSettingsSaveLog, ApexClass:PW_SetupSettingsService, ApexClass:PW_SetupSettingsSelector'
)
private class PW_SetupSettingsSaveLogTest {
    private static String deployment(Integer n) {
        return '0Af' + String.valueOf(n).leftPad(12, '0');
    }

    private static User admin() {
        return PW_TestDataFactory.user().withPermissionSetGroup('PW_Admin').insertOne();
    }

    private static User coordinator() {
        return PW_TestDataFactory.user().withPermissionSetGroup('PW_Coordinator').insertOne();
    }

    private static PW_SettingsSaveStatusDto statusOf(String jobId) {
        return PW_SetupServices.settings().getSettingsSaveStatus(jobId);
    }

    private static void logged(String severity, String contextId) {
        PW_TestDataFactoryPlatform.errorLog()
            .put('PW_Severity__c', severity)
            .put('PW_Source__c', 'PW_SetupSettingsService')
            .put('PW_Context_Id__c', contextId)
            .insertOne();
    }

    @IsTest
    static void aSaveIsSavingUntilItsCallbackLogs() {
        logged(PW_ErrorLog.SEVERITY_ERROR, deployment(2));
        System.runAs(admin()) {
            Test.startTest();
            PW_SettingsSaveStatusDto status = statusOf(deployment(1));
            Assert.isTrue(
                Limits.getQueries() <= 1,
                'Save status should use at most 1 SOQL query, used ' + Limits.getQueries()
            );
            Test.stopTest();
            Assert.areEqual('Saving', status.state, 'With no entry for this deployment, it is still saving');
            Assert.isNull(status.messageKey, 'A save in progress has no problem');
        }
    }

    @IsTest
    static void aSaveIsSavedOrFailedByItsLogEntry() {
        String longForm = String.valueOf(Id.valueOf(deployment(1)));
        logged(PW_ErrorLog.SEVERITY_INFO, longForm);
        logged(PW_ErrorLog.SEVERITY_ERROR, deployment(3));
        System.runAs(admin()) {
            PW_SettingsSaveStatusDto saved = statusOf(deployment(1));
            PW_SettingsSaveStatusDto savedLong = statusOf(longForm);
            PW_SettingsSaveStatusDto failed = statusOf(deployment(3));
            Assert.areEqual('Saved', saved.state, 'An INFO entry means the save went through');
            Assert.areEqual('Saved', savedLong.state, 'The 18 character Id finds the same entry');
            Assert.areEqual('Failed', failed.state, 'An ERROR entry means the org refused the save');
            Assert.areEqual('PW_Error_Set_Save_Failed', failed.messageKey, 'A failed save says why in plain words');
        }
    }

    @IsTest
    static void saveStatusNeedsAnAdminAndADeploymentId() {
        Map<String, String> keys = new Map<String, String>();
        System.runAs(admin()) {
            for (String jobId : new List<String>{ null, ' ', 'not an id', deployment(1) + '0000' }) {
                try {
                    statusOf(jobId);
                    keys.put(String.valueOf(jobId), 'answered');
                } catch (PW_Exception refused) {
                    keys.put(String.valueOf(jobId), refused.getLabelKey());
                }
            }
        }
        System.runAs(coordinator()) {
            try {
                statusOf(deployment(1));
                keys.put('coordinator', 'answered');
            } catch (PW_Exception refused) {
                keys.put('coordinator', refused.getLabelKey());
            }
        }
        for (String jobId : new List<String>{ 'null', ' ', 'not an id', deployment(1) + '0000' }) {
            Assert.areEqual('PW_Error_Validation', keys.get(jobId), 'A bad deployment Id is refused: ' + jobId);
        }
        Assert.areEqual('PW_Error_Set_Not_Admin', keys.get('coordinator'), 'Only a Portwood admin may ask');
    }

    @IsTest
    static void theCallbackLogsEachDeploymentByItsId() {
        System.runAs(admin()) {
            Metadata.DeployResult saved = new Metadata.DeployResult();
            saved.id = deployment(4);
            saved.status = Metadata.DeployStatus.SUCCEEDED;
            Metadata.DeployResult failed = new Metadata.DeployResult();
            failed.id = deployment(5);
            failed.status = Metadata.DeployStatus.FAILED;
            failed.errorMessage = 'Field is not writeable';
            PW_ErrorLog.Entry savedEntry = PW_SetupSettingsSaveLog.entryFor(saved);
            PW_ErrorLog.Entry failedEntry = PW_SetupSettingsSaveLog.entryFor(failed);
            Assert.areEqual(PW_ErrorLog.SEVERITY_INFO, savedEntry.severity, 'A saved deployment logs INFO');
            Assert.areEqual(deployment(4), savedEntry.contextId, 'The entry carries the deployment Id');
            Assert.areEqual(PW_ErrorLog.SEVERITY_ERROR, failedEntry.severity, 'A failed deployment logs ERROR');
            Assert.isTrue(failedEntry.message.contains('Field is not writeable'), 'The entry says what went wrong');
            Test.startTest();
            new PW_SetupSettingsService.MetadataDeployer().handleResult(saved, null);
            new PW_SetupSettingsService.MetadataDeployer().handleResult(failed, null);
            Test.stopTest();
            Assert.areEqual('Saved', statusOf(deployment(4)).state, 'A deployment that succeeded reads Saved');
            Assert.areEqual('Failed', statusOf(deployment(5)).state, 'A deployment that failed reads Failed');
        }
    }
}
