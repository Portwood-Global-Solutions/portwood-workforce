/**
 * Reads the sample-data plan for the Apex sample data loader (cards SET-007 to SET-010). The model
 * generator writes the plan into the static resource PW_SampleDataPlan, so an org loads sample data
 * with no outside connection. The reader reads the resource once per transaction, checks every rule
 * kind and object before anything is inserted, and gives the objects parents first.
 */
public with sharing class PW_SampleDataPlanReader {
    /** The static resource the model generator writes. */
    public static final String RESOURCE_NAME = 'PW_SampleDataPlan';
    /** The plan version this reader understands. */
    public static final Integer PLAN_VERSION = 1;
    /** Every rule kind the plan may use: the basic kinds (SET-008) and the people, place, and word kinds (SET-009). */
    public static final Set<String> KNOWN_KINDS = new Set<String>{
        'blank',
        'bool',
        'const',
        'copy',
        'currentUser',
        'date',
        'datetime',
        'list',
        'number',
        'offset',
        'parent',
        'pattern',
        'pick',
        'picks',
        'sampleKey',
        'sequence',
        'time',
        'firstName',
        'lastName',
        'fullName',
        'email',
        'phone',
        'company',
        'byAge',
        'guardian',
        'household',
        'street',
        'city',
        'state',
        'postalCode',
        'geo',
        'timeZone',
        'ip',
        'userAgent',
        'sentence',
        'paragraph',
        'code',
        'digest'
    };

    @TestVisible
    private static Plan cached;

    /** The whole plan: objects parents first, and the word lists the rules draw from. */
    public class Plan {
        /** Objects in load order: every object comes after the objects it depends on. */
        public List<PlanObject> objects = new List<PlanObject>();
        /** Word lists by name, such as firstNames and towns. */
        public Map<String, List<String>> words = new Map<String, List<String>>();

        /**
         * Finds an object by API name.
         * @param apiName the object's API name
         * @return the object, or null when the plan has none by that name
         */
        public PlanObject objectNamed(String apiName) {
            for (PlanObject candidate : objects) {
                if (candidate.apiName == apiName) {
                    return candidate;
                }
            }
            return null;
        }
    }

    /** One object of the plan: how many records to make and a rule for each field. */
    public class PlanObject {
        public String apiName;
        public Integer count;
        /** True when the count stays the same at every size. */
        public Boolean fixedCount;
        /** Objects this one's parent rules point to. */
        public List<String> dependsOn = new List<String>();
        /** Lookup fields whose values together never repeat. */
        public List<String> uniqueFields = new List<String>();
        /** Name field type: Standard, Text, or AutoNumber. */
        public String nameType;
        /** The Name rule, or null when the name is standard or automatic. */
        public Map<String, Object> nameRule;
        public List<PlanField> fields = new List<PlanField>();
    }

    /** One field of an object and the rule that fills it. */
    public class PlanField {
        public String apiName;
        public String type;
        public Boolean required;
        public Integer length;
        public Integer scale;
        public String referenceTo;
        /** True when no two records may share a value. */
        public Boolean unique;
        /** True when Portwood jobs keep the value up to date. */
        public Boolean systemManaged;
        /** False when no Portwood permission set can edit the field: the loader never writes it. */
        public Boolean writable;
        /** Picklist values, empty when the field has none. */
        public List<String> values = new List<String>();
        public String kind;
        public Map<String, Object> rule;
    }

    /**
     * The plan in PW_SampleDataPlan, read and checked once per transaction.
     * @return the plan, objects parents first
     */
    public static Plan read() {
        if (cached == null) {
            cached = readResource(RESOURCE_NAME);
        }
        return cached;
    }

    /**
     * Reads and checks the plan in a static resource.
     * @param resourceName the static resource's name
     * @return the plan, objects parents first
     */
    @TestVisible
    private static Plan readResource(String resourceName) {
        List<StaticResource> found = [
            SELECT Body
            FROM StaticResource
            WHERE Name = :resourceName AND NamespacePrefix = NULL
            WITH USER_MODE
            LIMIT 1
        ];
        if (found.isEmpty()) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'No static resource named ' + resourceName);
        }
        return parse(found[0].Body.toString());
    }

    /**
     * Turns plan JSON into a checked plan.
     * @param body the plan JSON
     * @return the plan, objects parents first
     */
    @TestVisible
    private static Plan parse(String body) {
        Map<String, Object> root = (Map<String, Object>) JSON.deserializeUntyped(body);
        if (root.get('version') != PLAN_VERSION) {
            throw PW_Exception.validation(
                PW_Exception.LABEL_VALIDATION,
                'The sample-data plan is not version ' + PLAN_VERSION
            );
        }
        Plan plan = new Plan();
        Map<String, Object> words = (Map<String, Object>) root.get('words');
        for (String name : words == null ? new Set<String>() : words.keySet()) {
            plan.words.put(name, strings(words.get(name)));
        }
        List<PlanObject> listed = new List<PlanObject>();
        for (Object item : (List<Object>) root.get('objects')) {
            listed.add(toObject((Map<String, Object>) item));
        }
        plan.objects = parentsFirst(listed);
        return plan;
    }

    // Builds one object and checks that the org has it and that every rule kind is known.
    private static PlanObject toObject(Map<String, Object> raw) {
        PlanObject result = new PlanObject();
        result.apiName = (String) raw.get('apiName');
        if (Type.forName(result.apiName) == null) {
            throw PW_Exception.validation(
                PW_Exception.LABEL_VALIDATION,
                'The sample-data plan names ' + result.apiName + ', which this org does not have'
            );
        }
        result.count = (Integer) raw.get('count');
        result.fixedCount = raw.get('fixedCount') == true;
        result.dependsOn = strings(raw.get('dependsOn'));
        result.uniqueFields = strings(raw.get('unique'));
        Map<String, Object> name = (Map<String, Object>) raw.get('name');
        result.nameType = (String) name.get('type');
        result.nameRule = (Map<String, Object>) name.get('rule');
        checkKinds(result.nameRule, result.apiName + '.Name');
        for (Object item : (List<Object>) raw.get('fields')) {
            result.fields.add(toField((Map<String, Object>) item, result.apiName));
        }
        return result;
    }

    // Builds one field and checks its rule.
    private static PlanField toField(Map<String, Object> raw, String objectName) {
        PlanField result = new PlanField();
        result.apiName = (String) raw.get('apiName');
        result.type = (String) raw.get('type');
        result.required = raw.get('required') == true;
        result.length = (Integer) raw.get('length');
        result.scale = (Integer) raw.get('scale');
        result.referenceTo = (String) raw.get('referenceTo');
        result.unique = raw.get('unique') == true;
        result.systemManaged = raw.get('systemManaged') == true;
        result.writable = raw.get('writable') != false;
        result.values = strings(raw.get('values'));
        result.rule = (Map<String, Object>) raw.get('rule');
        checkKinds(result.rule, objectName + '.' + result.apiName);
        result.kind = (String) result.rule.get('kind');
        return result;
    }

    // Checks a rule's kind and the kinds of the rules nested in it (byAge's minor and adult rules).
    private static void checkKinds(Map<String, Object> rule, String location) {
        if (rule == null) {
            return;
        }
        Object kind = rule.get('kind');
        if (!(kind instanceof String) || !KNOWN_KINDS.contains((String) kind)) {
            throw PW_Exception.validation(
                PW_Exception.LABEL_VALIDATION,
                location + ' has an unknown sample rule kind: ' + kind
            );
        }
        for (Object value : rule.values()) {
            if (value instanceof Map<String, Object> && ((Map<String, Object>) value).containsKey('kind')) {
                checkKinds((Map<String, Object>) value, location);
            }
        }
    }

    // Orders objects so each comes after the plan objects it depends on, keeping plan order otherwise.
    private static List<PlanObject> parentsFirst(List<PlanObject> listed) {
        Set<String> inPlan = new Set<String>();
        for (PlanObject item : listed) {
            inPlan.add(item.apiName);
        }
        List<PlanObject> ordered = new List<PlanObject>();
        Set<String> placed = new Set<String>();
        List<PlanObject> waiting = listed;
        while (!waiting.isEmpty()) {
            List<PlanObject> later = new List<PlanObject>();
            for (PlanObject item : waiting) {
                if (parentsPlaced(item, inPlan, placed)) {
                    ordered.add(item);
                    placed.add(item.apiName);
                } else {
                    later.add(item);
                }
            }
            if (later.size() == waiting.size()) {
                throw PW_Exception.validation(
                    PW_Exception.LABEL_VALIDATION,
                    'The sample-data plan has a parent loop through ' + later[0].apiName
                );
            }
            waiting = later;
        }
        return ordered;
    }

    // True when every plan object the object depends on is already placed.
    private static Boolean parentsPlaced(PlanObject item, Set<String> inPlan, Set<String> placed) {
        for (String parent : item.dependsOn) {
            if (inPlan.contains(parent) && !placed.contains(parent)) {
                return false;
            }
        }
        return true;
    }

    // A JSON list as strings; an empty list when the value is missing.
    private static List<String> strings(Object value) {
        List<String> result = new List<String>();
        for (Object item : value == null ? new List<Object>() : (List<Object>) value) {
            result.add(String.valueOf(item));
        }
        return result;
    }
}
