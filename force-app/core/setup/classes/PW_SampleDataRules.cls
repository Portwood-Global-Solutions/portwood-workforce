/**
 * Turns the sample-data plan's field rules into record values for PW_SampleDataJob (card SET-008).
 * It handles the 17 basic rule kinds. For any other kind it finds the class that handles it by name
 * (Type.forName), each implementing KindSet, so the people, place, and word kinds (SET-009) plug in
 * without changing this class. Every value comes from a random stream keyed by the seed, the field,
 * and the record's number, so the same seed always gives the same records, however the job splits
 * its steps.
 */
public with sharing class PW_SampleDataRules {
    /** The kinds this class handles itself. */
    public static final Set<String> BASIC_KINDS = new Set<String>{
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
        'time'
    };
    /** The class that handles each other kind (card SET-009). */
    public static final Map<String, String> KIND_SETS = new Map<String, String>{
        'firstName' => 'PW_SampleDataPeople',
        'lastName' => 'PW_SampleDataPeople',
        'fullName' => 'PW_SampleDataPeople',
        'email' => 'PW_SampleDataPeople',
        'phone' => 'PW_SampleDataPeople',
        'company' => 'PW_SampleDataPeople',
        'byAge' => 'PW_SampleDataPeople',
        'guardian' => 'PW_SampleDataPeople',
        'household' => 'PW_SampleDataPeople',
        'street' => 'PW_SampleDataPlaces',
        'city' => 'PW_SampleDataPlaces',
        'state' => 'PW_SampleDataPlaces',
        'postalCode' => 'PW_SampleDataPlaces',
        'geo' => 'PW_SampleDataPlaces',
        'timeZone' => 'PW_SampleDataPlaces',
        'ip' => 'PW_SampleDataPlaces',
        'userAgent' => 'PW_SampleDataPlaces',
        'sentence' => 'PW_SampleDataWords',
        'paragraph' => 'PW_SampleDataWords',
        'code' => 'PW_SampleDataWords',
        'digest' => 'PW_SampleDataWords'
    };
    /** Rules that read other records; they run after every other field of the record. */
    private static final Set<String> RELATIONAL_KINDS = new Set<String>{ 'household', 'guardian', 'byAge', 'copy' };
    /** Basic kinds this class gives values for itself; the other basic kinds have their own classes. */
    private static final Set<String> SIMPLE_KINDS = new Set<String>{
        'blank',
        'bool',
        'const',
        'currentUser',
        'sampleKey',
        'pattern'
    };
    /** The class that handles each basic kind that is not simple. */
    private static final Map<String, String> BASIC_CLASSES = new Map<String, String>{
        'date' => 'PW_SampleDataTimes',
        'datetime' => 'PW_SampleDataTimes',
        'time' => 'PW_SampleDataTimes',
        'offset' => 'PW_SampleDataTimes',
        'list' => 'PW_SampleDataChoices',
        'pick' => 'PW_SampleDataChoices',
        'picks' => 'PW_SampleDataChoices',
        'number' => 'PW_SampleDataChoices',
        'parent' => 'PW_SampleDataRecords',
        'copy' => 'PW_SampleDataRecords',
        'sequence' => 'PW_SampleDataRecords'
    };
    private static final Set<String> NUMERIC_TYPES = new Set<String>{ 'Number', 'Currency', 'Percent' };

    /** The seed every random stream is keyed by. */
    public final String seed;
    /** The plan, with its word lists. */
    public final PW_SampleDataPlanReader.Plan plan;
    /** The state the job carries from run to run. */
    public final State state;
    /** The day date rules count from: today, unless a test sets another. */
    public Date today = Date.today();
    /** The records this step's rules make besides the plan's own, and lookups waiting for an Id. */
    public final PW_SampleDataLinks links = new PW_SampleDataLinks();
    private final Map<String, KindSet> kindSets = new Map<String, KindSet>();

    /**
     * A class that handles rule kinds this class does not. It returns the field's value, or puts
     * the values on draft.record itself (a geo rule sets two fields) and returns null.
     */
    public interface KindSet {
        /**
         * The value a rule gives the field being filled.
         * @param draft the record being made: its rules, field, and random stream
         * @param rule the rule, which may be nested in another (byAge)
         * @return the value, or null to leave the field as it is
         */
        Object value(Draft draft, Map<String, Object> rule);
    }

    /** What the job keeps between runs: the Ids made so far and the counters rules read. */
    public class State {
        /** Ids made so far, by object, for parent rules. */
        public Map<String, List<Id>> ids = new Map<String, List<Id>>();
        /** Counters by key, such as the records made under each master record. */
        public Map<String, Integer> counters = new Map<String, Integer>();
        /** Values already used, by key, for rules whose values never repeat. */
        public Map<String, Set<String>> used = new Map<String, Set<String>>();
        /** How many records of each object this load makes; an object left out makes its plan count. */
        public Map<String, Integer> counts = new Map<String, Integer>();
        /** What other rule classes keep from run to run, by key (the household layout). */
        public Map<String, Object> kept = new Map<String, Object>();
    }

    /** One record being made, and the field being filled. */
    public class Draft {
        /** The rules making the record: the seed, the word lists, and the Ids made so far. */
        public PW_SampleDataRules rules;
        public PW_SampleDataPlanReader.PlanObject planObject;
        public SObject record;
        /** The record's number within its object, from 0, across every step. */
        public Integer index;
        /** The field being filled. */
        public PW_SampleDataPlanReader.PlanField field;
        /** The random stream of the field being filled. */
        public PW_SampleDataRandom random;
    }

    /**
     * Rules for one load.
     * @param seed the seed
     * @param plan the plan
     * @param state the Ids and counters from earlier runs
     */
    public PW_SampleDataRules(String seed, PW_SampleDataPlanReader.Plan plan, State state) {
        this.seed = seed;
        this.plan = plan;
        this.state = state;
    }

    /**
     * Makes one record from the plan: the name, then parent rules, the other rules, offsets (which
     * read other fields), and last the rules that read other records.
     * @param planObject the object
     * @param index the record's number within its object, from 0
     * @return the record, or null when a join object has no unused pair of parents left
     */
    public SObject make(PW_SampleDataPlanReader.PlanObject planObject, Integer index) {
        Draft draft = new Draft();
        draft.rules = this;
        draft.planObject = planObject;
        draft.index = index;
        draft.record = (SObject) Type.forName(planObject.apiName).newInstance();
        if (planObject.nameRule != null) {
            draft.field = new PW_SampleDataPlanReader.PlanField();
            draft.field.apiName = 'Name';
            draft.field.type = 'Text';
            draft.random = random(planObject.apiName + '.Name', index);
            draft.record.put('Name', new PW_SampleDataChoices().name(draft, planObject.nameRule));
        }
        fillKinds(draft, new Set<String>{ 'parent' }, true);
        if (!new PW_SampleDataRecords().pairUp(draft)) {
            return null;
        }
        Set<String> later = new Set<String>(RELATIONAL_KINDS);
        later.addAll(new Set<String>{ 'parent', 'offset' });
        fillKinds(draft, later, false);
        fillKinds(draft, new Set<String>{ 'offset' }, true);
        fillKinds(draft, RELATIONAL_KINDS, true);
        PW_SampleDataHouseholds.markNotHousehold(draft);
        return draft.record;
    }

    /**
     * The random stream for a field of one record.
     * @param key the object and field, such as PW_Shift__c.PW_Start__c
     * @param index the record's number
     * @return a stream that gives the same numbers for the same seed, key, and number
     */
    public PW_SampleDataRandom random(String key, Integer index) {
        return new PW_SampleDataRandom(seed + '|' + key + '|' + index);
    }

    /**
     * A word list from the plan, such as firstNames.
     * @param name the list's name
     * @return the words, empty when the plan has no such list
     */
    public List<String> words(String name) {
        List<String> found = plan.words.get(name);
        return found == null ? new List<String>() : found;
    }

    /**
     * The set of values used so far under a key, kept from run to run.
     * @param key the key, such as the object and field
     * @return the set; add to it to mark a value used
     */
    public Set<String> usedValues(String key) {
        if (!state.used.containsKey(key)) {
            state.used.put(key, new Set<String>());
        }
        return state.used.get(key);
    }

    /**
     * The value a rule gives the draft's field. A rule's blank chance is applied first.
     * @param draft the record being made, with its field and the field's random stream
     * @param rule the rule
     * @return the value, or null for none
     */
    public Object valueOf(Draft draft, Map<String, Object> rule) {
        Object blank = rule.get('blank');
        if (blank != null && draft.random.chance(decimalOf(blank).doubleValue())) {
            return null;
        }
        String kind = (String) rule.get('kind');
        if (!SIMPLE_KINDS.contains(kind)) {
            return kindSet(kind).value(draft, rule);
        }
        return simpleValue(draft, rule);
    }

    // Fills the writable fields whose rule kind is (or, with only false, is not) in kinds.
    private void fillKinds(Draft draft, Set<String> kinds, Boolean only) {
        for (PW_SampleDataPlanReader.PlanField field : draft.planObject.fields) {
            if (field.writable && kinds.contains(field.kind) == only) {
                draft.field = field;
                draft.random = random(draft.planObject.apiName + '.' + field.apiName, draft.index);
                Object covered = new PW_SampleDataChoices().coverage(draft);
                Object value = covered != null ? covered : valueOf(draft, field.rule);
                if (value != null) {
                    draft.record.put(field.apiName, coerce(field, value));
                }
            }
        }
    }

    // bool, const, currentUser, sampleKey, and pattern (blank gives null).
    private Object simpleValue(Draft draft, Map<String, Object> rule) {
        String kind = (String) rule.get('kind');
        Object result;
        switch on kind {
            when 'bool' {
                result = draft.random.chance(num(rule, 'p', 0.5));
            }
            when 'const' {
                result = rule.get('value');
            }
            when 'currentUser' {
                result = UserInfo.getUserId();
            }
            when 'sampleKey' {
                result = sampleKey(draft.planObject.apiName, draft.index);
            }
            when 'pattern' {
                result = ((String) rule.get('pattern')).replace('{n}', String.valueOf(draft.index + 1));
            }
        }
        return result;
    }

    /**
     * The loader's own key: sd-, 12 hex digits from the seed and object, and the record's number.
     * @param objectName the object
     * @param index the record's number
     * @return the key
     */
    public String sampleKey(String objectName, Integer index) {
        Blob digest = Crypto.generateDigest('SHA-256', Blob.valueOf(seed + '|' + objectName));
        return 'sd-' + EncodingUtil.convertToHex(digest).left(12) + '-' + (index + 1);
    }

    // The class that handles a kind this class does not, found by name once.
    private KindSet kindSet(String kind) {
        if (!kindSets.containsKey(kind)) {
            String className = BASIC_CLASSES.containsKey(kind) ? BASIC_CLASSES.get(kind) : KIND_SETS.get(kind);
            Type found = className == null ? null : Type.forName(className);
            if (found == null) {
                throw PW_Exception.validation(
                    PW_Exception.LABEL_VALIDATION,
                    'No sample rule class handles the kind ' + kind
                );
            }
            kindSets.put(kind, (KindSet) found.newInstance());
        }
        return kindSets.get(kind);
    }

    // Fits a value to the field: numbers to its scale, text to its length, checkboxes to true or false.
    private static Object coerce(PW_SampleDataPlanReader.PlanField field, Object value) {
        if (NUMERIC_TYPES.contains(field.type)) {
            return decimalOf(value).setScale(field.scale == null ? 0 : field.scale, RoundingMode.HALF_UP);
        }
        if (field.type == 'Checkbox') {
            return Boolean.valueOf(String.valueOf(value));
        }
        if (value instanceof String && field.length != null) {
            return ((String) value).left(field.length);
        }
        return value;
    }

    /**
     * A number from a rule, or a default.
     * @param rule the rule
     * @param key the rule's key
     * @param fallback the value when the rule has none
     * @return the number
     */
    public static Double num(Map<String, Object> rule, String key, Decimal fallback) {
        Object value = rule.get(key);
        return (value == null ? fallback : decimalOf(value)).doubleValue();
    }

    /**
     * A JSON number as a Decimal, whether the JSON held a whole number or not.
     * @param value the number
     * @return the Decimal
     */
    public static Decimal decimalOf(Object value) {
        return Decimal.valueOf(String.valueOf(value));
    }

    /**
     * A JSON list as strings.
     * @param value the list, or null
     * @return the strings, empty for null
     */
    public static List<String> strings(Object value) {
        List<String> result = new List<String>();
        for (Object item : value == null ? new List<Object>() : (List<Object>) value) {
            result.add(String.valueOf(item));
        }
        return result;
    }
}
