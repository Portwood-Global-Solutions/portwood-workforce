/**
 * Answers which records the running user can read, so a service shows a lookup's parent fields only
 * for parents the caller can open (PLT-019, RT-45). A user-mode query still answers a lookup parent's
 * fields, such as PW_Contact__r.Name, for a parent its user cannot open: sharing filters the rows of
 * the object queried, not the records its lookups point at.
 *
 * Call it once per answer with every parent Id about to be shown, and show a parent's fields only for
 * the Ids it answers. Master-detail parents, objects whose org-wide default is Read, and User lookups
 * need no check. Inherited sharing: the caller's with-sharing service decides, and each query runs in
 * user mode whatever the caller is.
 */
public inherited sharing class PW_ReadableRecords {
    /**
     * Answers the Ids the running user can read, with one user-mode query per object type among them.
     * A type the user has no Read on answers none, with no error. Nulls and duplicates are ignored.
     * @param recordIds Ids of any object types; null or empty makes no query
     * @return the Ids the running user can read; never null
     */
    public static Set<Id> readable(Set<Id> recordIds) {
        Set<Id> answer = new Set<Id>();
        for (List<Id> sameType : byType(recordIds).values()) {
            answer.addAll(readableOfOneType(sameType));
        }
        return answer;
    }

    private static Map<Schema.SObjectType, List<Id>> byType(Set<Id> recordIds) {
        Map<Schema.SObjectType, List<Id>> grouped = new Map<Schema.SObjectType, List<Id>>();
        for (Id recordId : recordIds == null ? new Set<Id>() : recordIds) {
            if (recordId == null) {
                continue;
            }
            Schema.SObjectType type = recordId.getSObjectType();
            if (!grouped.containsKey(type)) {
                grouped.put(type, new List<Id>());
            }
            grouped.get(type).add(recordId);
        }
        return grouped;
    }

    private static Set<Id> readableOfOneType(List<Id> sameType) {
        Schema.DescribeSObjectResult describe = sameType[0]
            .getSObjectType()
            .getDescribe(SObjectDescribeOptions.DEFERRED);
        if (!describe.isAccessible() || !describe.isQueryable()) {
            return new Set<Id>();
        }
        Map<String, Object> binds = new Map<String, Object>{ 'recordIds' => sameType };
        String soql = 'SELECT Id FROM ' + describe.getName() + ' WHERE Id IN :recordIds';
        return new Map<Id, SObject>(Database.queryWithBinds(soql, binds, AccessLevel.USER_MODE)).keySet();
    }
}
