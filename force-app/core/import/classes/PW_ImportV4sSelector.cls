/**
 * Reads for the Volunteers for Salesforce (V4S) migration. Portwood holds no compile-time reference
 * to any V4S type, so these queries are dynamic: the object and field names come only from the
 * fixed list in PW_ImportV4sService, after a describe check has shown they exist, and are checked
 * here to be plain API names. Every query runs in user mode.
 */
public inherited sharing class PW_ImportV4sSelector {
    private static final Pattern API_NAME = Pattern.compile('^[A-Za-z][A-Za-z0-9_]{0,79}$');

    /**
     * Counts an object's records, optionally only those with a field filled in.
     * @param objectName the object's API name, from the service's fixed list
     * @param filledField a field that must not be blank, or null to count every record
     * @return the count the running user can see
     */
    public Integer countRecords(String objectName, String filledField) {
        String soql = 'SELECT COUNT() FROM ' + checked(objectName);
        if (filledField != null) {
            soql += ' WHERE ' + checked(filledField) + ' != NULL';
        }
        return Database.countQueryWithBinds(soql, new Map<String, Object>(), AccessLevel.USER_MODE);
    }

    /**
     * Reads an object's records with some fields, oldest first.
     * @param objectName the object's API name, from the service's fixed list
     * @param fields field API names that exist on the object
     * @param maxRows the most records to read
     * @return the records the running user can see
     */
    public List<SObject> selectRecords(String objectName, List<String> fields, Integer maxRows) {
        Set<String> names = new Set<String>{ 'Id' };
        for (String field : fields) {
            names.add(checked(field));
        }
        String soql =
            'SELECT ' +
            String.join(new List<String>(names), ', ') +
            ' FROM ' +
            checked(objectName) +
            ' ORDER BY CreatedDate ASC, Id ASC LIMIT :maxRows';
        return Database.queryWithBinds(soql, new Map<String, Object>{ 'maxRows' => maxRows }, AccessLevel.USER_MODE);
    }

    private static String checked(String apiName) {
        if (apiName == null || !API_NAME.matcher(apiName).matches()) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'Not an API name');
        }
        return apiName;
    }
}
