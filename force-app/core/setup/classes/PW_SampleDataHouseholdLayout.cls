/**
 * Who lives where, for one object of the sample-data plan (card SET-009): which records share a
 * family household and who manages it, planned the first time the object's household rule runs in a
 * load and kept from run to run in the job's state. As tools/sample-data/households.ts plans them:
 * families first, from record 0, until about `share` of the people are in one; then, with `solo`,
 * everyone else alone.
 */
public with sharing class PW_SampleDataHouseholdLayout {
    /** The role of a household's first member, who manages it. */
    public static final String MANAGER = 'manager';
    /** The role of someone in a household of their own. */
    public static final String SOLO = 'solo';

    private static final Double HALF = 0.5;

    /** Each record's role by its number: manager, partner, minor, or solo. */
    public Map<Integer, String> roles = new Map<Integer, String>();
    /** Each member's manager, by record number. */
    public Map<Integer, Integer> managerOf = new Map<Integer, Integer>();
    /** Each family household's Account, by its manager's number. */
    public Map<Integer, SObject> accounts = new Map<Integer, SObject>();
    /** Each family household's manager, by number. */
    public Map<Integer, SObject> managers = new Map<Integer, SObject>();
    /** How many household Accounts have been made. */
    public Integer made = 0;

    /**
     * The layout of the draft's object, planned the first time its household rule runs in a load.
     * @param draft the record being made, with the household field
     * @param rule the household rule
     * @return the layout
     */
    public static PW_SampleDataHouseholdLayout of(PW_SampleDataRules.Draft draft, Map<String, Object> rule) {
        String key = keyOf(draft.planObject.apiName);
        if (!draft.rules.state.kept.containsKey(key)) {
            draft.rules.state.kept.put(key, plan(draft, rule));
        }
        return (PW_SampleDataHouseholdLayout) draft.rules.state.kept.get(key);
    }

    /**
     * The layout planned for an object so far in this load.
     * @param rules the rules, with the job's state
     * @param objectName the object
     * @return the layout, or null when the object has no household rule or it has not run yet
     */
    public static PW_SampleDataHouseholdLayout kept(PW_SampleDataRules rules, String objectName) {
        return (PW_SampleDataHouseholdLayout) rules.state.kept.get(keyOf(objectName));
    }

    private static String keyOf(String objectName) {
        return 'households:' + objectName;
    }

    // Families first, from record 0, until about `share` of the people are in one; then solo.
    private static PW_SampleDataHouseholdLayout plan(PW_SampleDataRules.Draft draft, Map<String, Object> rule) {
        PW_SampleDataRules rules = draft.rules;
        PW_SampleDataPlanReader.PlanObject planObject = draft.planObject;
        PW_SampleDataHouseholdLayout layout = new PW_SampleDataHouseholdLayout();
        Integer count = countOf(rules, planObject);
        Integer people = Decimal.valueOf(count * PW_SampleDataRules.num(rule, 'share', 0))
            .round(RoundingMode.HALF_UP)
            .intValue();
        List<Integer> size = sizeRange(rule);
        PW_SampleDataRandom random = rules.random(planObject.apiName + '.' + draft.field.apiName + '.households', 0);
        Integer next = 0;
        while (next < people) {
            Integer members = random.between(size[0], size[1]);
            if (next + members > count) {
                break;
            }
            Boolean partner = random.chance(HALF);
            for (Integer member = 0; member < members; member++) {
                layout.roles.put(next + member, roleOf(member, partner));
                layout.managerOf.put(next + member, next);
            }
            next += members;
        }
        for (Integer index = 0; index < count && rule.get('solo') == true; index++) {
            if (!layout.roles.containsKey(index)) {
                layout.roles.put(index, SOLO);
                layout.managerOf.put(index, index);
            }
        }
        return layout;
    }

    private static String roleOf(Integer member, Boolean partner) {
        if (member == 0) {
            return MANAGER;
        }
        return member == 1 && partner ? 'partner' : 'minor';
    }

    private static List<Integer> sizeRange(Map<String, Object> rule) {
        List<Object> size = (List<Object>) rule.get('size');
        if (size == null || size.isEmpty()) {
            return new List<Integer>{ 2, 4 };
        }
        Integer low = Math.max(1, PW_SampleDataRules.decimalOf(size[0]).intValue());
        Integer high = size.size() > 1 ? PW_SampleDataRules.decimalOf(size[1]).intValue() : low;
        return new List<Integer>{ low, Math.max(low, high) };
    }

    /**
     * How many records of an object this load makes.
     * @param rules the rules, with the counts the job was given
     * @param planObject the object
     * @return the count given, or the plan's count
     */
    public static Integer countOf(PW_SampleDataRules rules, PW_SampleDataPlanReader.PlanObject planObject) {
        Integer count = rules.state.counts.get(planObject.apiName);
        return count == null ? planObject.count : count;
    }
}
