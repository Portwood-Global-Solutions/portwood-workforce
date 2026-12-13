/** parent, copy, and sequence, and keeping a join object's pairs from repeating. */
public with sharing class PW_SampleDataRecords implements PW_SampleDataRules.KindSet {
    /** Parent field values read for copy rules in this transaction, by object and field. */
    private static Map<String, Map<Id, Object>> copied = new Map<String, Map<Id, Object>>();

    /**
     * The value of a parent, copy, or sequence rule.
     * @param draft the record being made
     * @param rule the rule
     * @return the value
     */
    public Object value(PW_SampleDataRules.Draft draft, Map<String, Object> rule) {
        String kind = (String) rule.get('kind');
        if (kind == 'parent') {
            return parentId(draft, rule);
        }
        if (kind == 'copy') {
            return copyValue(draft, (String) rule.get('from'), (String) rule.get('field'));
        }
        return sequence(draft);
    }

    // A parent made earlier: in turn with the spread strategy, else at random.
    private Id parentId(PW_SampleDataRules.Draft draft, Map<String, Object> rule) {
        List<Id> candidates = draft.rules.state.ids.get(draft.field.referenceTo);
        if (candidates == null || candidates.isEmpty()) {
            return null;
        }
        if (rule.get('strategy') == 'spread') {
            return candidates[Math.mod(draft.index, candidates.size())];
        }
        return (Id) draft.random.pick(candidates);
    }

    // The record's place among the records made under the same master record (or the object).
    private Integer sequence(PW_SampleDataRules.Draft draft) {
        String key = 'sequence:' + draft.planObject.apiName;
        for (PW_SampleDataPlanReader.PlanField field : draft.planObject.fields) {
            if (field.type == 'MasterDetail' && draft.record.get(field.apiName) != null) {
                key += ':' + draft.record.get(field.apiName);
                break;
            }
        }
        Map<String, Integer> counters = draft.rules.state.counters;
        Integer next = (counters.containsKey(key) ? counters.get(key) : 0) + 1;
        counters.put(key, next);
        return next;
    }

    /**
     * Keeps a join object's pair of parents from repeating: moves to the next unused pair.
     * @param draft the record being made, with its parent rules applied
     * @return false when every pair is used
     */
    public Boolean pairUp(PW_SampleDataRules.Draft draft) {
        List<String> names = draft.planObject.uniqueFields;
        List<List<Id>> lists = new List<List<Id>>();
        List<Integer> start = new List<Integer>();
        Integer total = 1;
        for (String name : names) {
            List<Id> candidates = draft.rules.state.ids.get(referenceOf(draft.planObject, name));
            if (candidates == null || candidates.isEmpty()) {
                return true;
            }
            lists.add(candidates);
            start.add(Math.max(0, candidates.indexOf((Id) draft.record.get(name))));
            total *= candidates.size();
        }
        Set<String> used = draft.rules.usedValues('pair:' + draft.planObject.apiName);
        for (Integer step = 0; step < total && !names.isEmpty(); step++) {
            List<Id> pair = nthPair(lists, start, step);
            if (used.add(String.join(pair, '|'))) {
                for (Integer at = 0; at < names.size(); at++) {
                    draft.record.put(names[at], pair[at]);
                }
                return true;
            }
        }
        return names.isEmpty();
    }

    // The pair `step` places after start, changing the last field first.
    private List<Id> nthPair(List<List<Id>> lists, List<Integer> start, Integer step) {
        List<Integer> tuple = start.clone();
        Integer carry = step;
        for (Integer position = tuple.size() - 1; position >= 0 && carry > 0; position--) {
            Integer size = lists[position].size();
            Integer sum = tuple[position] + carry;
            tuple[position] = Math.mod(sum, size);
            carry = sum / size;
        }
        List<Id> pair = new List<Id>();
        for (Integer position = 0; position < tuple.size(); position++) {
            pair.add(lists[position][tuple[position]]);
        }
        return pair;
    }

    // The object a lookup field of the plan object points at.
    private String referenceOf(PW_SampleDataPlanReader.PlanObject planObject, String fieldName) {
        for (PW_SampleDataPlanReader.PlanField field : planObject.fields) {
            if (field.apiName == fieldName) {
                return field.referenceTo;
            }
        }
        return null;
    }

    /**
     * The value of a field on the parent record a lookup of the draft points at (the copy rule).
     * Reads the field of every parent made so far with one query, once per field.
     * @param draft the record being made
     * @param lookup the lookup field on the draft
     * @param fieldName the field to read on the parent
     * @return the parent's value, or null
     */
    public Object copyValue(PW_SampleDataRules.Draft draft, String lookup, String fieldName) {
        Id parentId = (Id) draft.record.get(lookup);
        if (parentId == null) {
            return null;
        }
        String parentType = parentId.getSObjectType().getDescribe(SObjectDescribeOptions.DEFERRED).getName();
        String key = parentType + '.' + fieldName;
        if (!copied.containsKey(key) || !copied.get(key).containsKey(parentId)) {
            copied.put(key, readField(draft.rules, parentType, fieldName));
        }
        return copied.get(key).get(parentId);
    }

    /**
     * A field of every record made so far of an object, by Id (one query).
     * @param rules the rules, with the Ids made so far
     * @param objectName the object
     * @param fieldName the field, checked against the object's fields
     * @return the values by record Id
     */
    private Map<Id, Object> readField(PW_SampleDataRules rules, String objectName, String fieldName) {
        Map<String, SObjectField> fields = ((SObject) Type.forName(objectName).newInstance())
            .getSObjectType()
            .getDescribe(SObjectDescribeOptions.DEFERRED)
            .fields.getMap();
        SObjectField token = fields.get(fieldName);
        if (token == null) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, objectName + ' has no field ' + fieldName);
        }
        List<Id> ids = rules.state.ids.containsKey(objectName) ? rules.state.ids.get(objectName) : new List<Id>();
        String soql = 'SELECT Id, ' + token.getDescribe().getName() + ' FROM ' + objectName + ' WHERE Id IN :ids';
        Map<Id, Object> values = new Map<Id, Object>();
        for (
            SObject row : Database.queryWithBinds(soql, new Map<String, Object>{ 'ids' => ids }, AccessLevel.USER_MODE)
        ) {
            values.put(row.Id, row.get(fieldName));
        }
        return values;
    }
}
