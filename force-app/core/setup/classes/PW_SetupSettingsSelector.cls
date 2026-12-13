/**
 * Every user-mode query on Portwood Settings (PW_Settings__mdt) for the Settings part of the Setup
 * service. The field list comes from the type's own describe, never from a caller, and the record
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
}
