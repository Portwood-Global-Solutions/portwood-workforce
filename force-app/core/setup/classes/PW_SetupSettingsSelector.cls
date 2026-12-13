/**
 * Every user-mode query for the Settings part of the Setup service: Portwood Settings
 * (PW_Settings__mdt) and the log entries settings deployments write. For Portwood Settings,
 * the field list comes from the type's own describe, never from a caller, and the record
 * name is a bind variable.
 */
public inherited sharing class PW_SetupSettingsSelector {
    /** The Portwood Settings record Portwood reads. */
    public static final String DEFAULT_RECORD = 'Default';

    /**
     * Reads the Default Portwood Settings record with the given fields, in user mode.
     * @param fieldNames API names of PW_Settings__mdt fields, from its describe
     * @return the record, or null when the running user cannot see it
     */
    public PW_Settings__mdt selectDefault(Set<String> fieldNames) {
        Set<String> known = PW_Settings__mdt.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED)
            .fields.getMap()
            .keySet();
        List<String> columns = new List<String>{ 'Id' };
        for (String fieldName : fieldNames) {
            if (known.contains(fieldName.toLowerCase())) {
                columns.add(fieldName);
            }
        }
        List<PW_Settings__mdt> found = Database.queryWithBinds(
            'SELECT ' + String.join(columns, ', ') + ' FROM PW_Settings__mdt WHERE DeveloperName = :recordName LIMIT 1',
            new Map<String, Object>{ 'recordName' => DEFAULT_RECORD },
            AccessLevel.USER_MODE
        );
        return found.isEmpty() ? null : found[0];
    }

    /**
     * Reads the newest log entry a settings deployment's callback wrote, in user mode.
     * @param deploymentIds the deployment Id in its 15 and 18 character forms
     * @return the entry, or null while the deployment is still running
     */
    public PW_Error_Log__c saveLogFor(Set<String> deploymentIds) {
        List<PW_Error_Log__c> found = Database.queryWithBinds(
            'SELECT Id, PW_Severity__c FROM PW_Error_Log__c WHERE PW_Context_Id__c IN :deploymentIds' +
            ' ORDER BY CreatedDate DESC, Id DESC LIMIT 1',
            new Map<String, Object>{ 'deploymentIds' => deploymentIds },
            AccessLevel.USER_MODE
        );
        return found.isEmpty() ? null : found[0];
    }
}
