/**
 * Base class for every Portwood selector. A selector owns the SOQL for one object: it names the
 * object and its field list, and its methods pass a fixed condition plus bind values to
 * `queryWhere`. Every query runs in user mode, so object, field, and sharing access are enforced
 * for the running user.
 *
 * Conditions are written by developers, never built from user input; values always go in binds.
 * A condition holding a quote character is refused so literal values cannot slip in.
 */
public abstract inherited sharing class PW_Selector {
    /**
     * The object this selector reads.
     * @return the object type
     */
    protected abstract Schema.SObjectType getSObjectType();

    /**
     * The fields every query from this selector returns. Id is always added.
     * @return the fields
     */
    protected abstract List<Schema.SObjectField> getFields();

    /**
     * The ORDER BY clause, without the keywords. Override to change it.
     * @return the order, for example `PW_Start__c ASC, Id ASC`
     */
    protected virtual String getOrderBy() {
        return 'Id ASC';
    }

    /**
     * Reads records by Id.
     * @param ids the record Ids
     * @return the records the running user can see, in selector order
     */
    public List<SObject> selectById(Set<Id> ids) {
        if (ids == null || ids.isEmpty()) {
            return new List<SObject>();
        }
        return queryWhere('Id IN :ids', new Map<String, Object>{ 'ids' => ids });
    }

    /**
     * Runs the selector query with a condition, in user mode.
     * @param condition the WHERE clause without the keyword, using `:name` binds for every value
     * @param binds bind values by name
     * @return the records
     */
    protected List<SObject> queryWhere(String condition, Map<String, Object> binds) {
        return Database.queryWithBinds(buildQuery(condition, null), safeBinds(binds), AccessLevel.USER_MODE);
    }

    /**
     * Runs the selector query with a condition and a row limit, in user mode.
     * @param condition the WHERE clause without the keyword, using `:name` binds for every value
     * @param binds bind values by name
     * @param maxRows the most rows to return
     * @return the records
     */
    protected List<SObject> queryWhere(String condition, Map<String, Object> binds, Integer maxRows) {
        return Database.queryWithBinds(buildQuery(condition, maxRows), safeBinds(binds), AccessLevel.USER_MODE);
    }

    /**
     * Returns a query locator for a batch job, in user mode.
     * @param condition the WHERE clause without the keyword, using `:name` binds for every value
     * @param binds bind values by name
     * @return the query locator
     */
    protected Database.QueryLocator locatorWhere(String condition, Map<String, Object> binds) {
        return Database.getQueryLocatorWithBinds(buildQuery(condition, null), safeBinds(binds), AccessLevel.USER_MODE);
    }

    /**
     * Counts records matching a condition, in user mode.
     * @param condition the WHERE clause without the keyword, using `:name` binds for every value
     * @param binds bind values by name
     * @return the count
     */
    protected Integer countWhere(String condition, Map<String, Object> binds) {
        String soql = 'SELECT COUNT() FROM ' + objectName() + ' WHERE ' + checkedCondition(condition);
        return Database.countQueryWithBinds(soql, safeBinds(binds), AccessLevel.USER_MODE);
    }

    /**
     * Builds the full SOQL text for a condition.
     * @param condition the WHERE clause without the keyword
     * @param maxRows the most rows to return, or null for no limit
     * @return the SOQL text
     */
    @TestVisible
    protected String buildQuery(String condition, Integer maxRows) {
        String soql =
            'SELECT ' +
            String.join(fieldNames(), ', ') +
            ' FROM ' +
            objectName() +
            ' WHERE ' +
            checkedCondition(condition) +
            ' ORDER BY ' +
            getOrderBy();
        if (maxRows != null) {
            soql += ' LIMIT ' + Math.max(maxRows, 0);
        }
        return soql;
    }

    private List<String> fieldNames() {
        List<String> names = new List<String>{ 'Id' };
        Set<String> seen = new Set<String>{ 'id' };
        for (Schema.SObjectField field : getFields()) {
            String name = field.toString();
            if (seen.add(name.toLowerCase())) {
                names.add(name);
            }
        }
        return names;
    }

    private String objectName() {
        return getSObjectType().getDescribe(SObjectDescribeOptions.DEFERRED).getName();
    }

    private static String checkedCondition(String condition) {
        if (String.isBlank(condition)) {
            throw new PW_Exception('A selector condition is required');
        }
        if (condition.contains('\'')) {
            throw new PW_Exception('Selector conditions take values through binds, not quoted text');
        }
        return condition;
    }

    private static Map<String, Object> safeBinds(Map<String, Object> binds) {
        return binds == null ? new Map<String, Object>() : binds;
    }
}
