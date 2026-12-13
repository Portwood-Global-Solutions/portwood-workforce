/**
 * How many records of each object each sample size loads (card SET-010): Small about 500, Medium
 * about 2,000, and Large about 10,000. The sizes scale from the plan's counts the way
 * tools/sample-data/sizes.ts scales its volume size: fixed-count objects, and objects with fewer
 * than ACTIVITY_THRESHOLD records in the plan, keep the plan's count; the activity objects share
 * the rest of the target, leaving room for the household Accounts the household rule adds.
 */
public with sharing class PW_SampleDataPlanner {
    /** The records each size aims for in all. */
    public static final Map<String, Integer> TARGETS = new Map<String, Integer>{
        'Small' => 500,
        'Medium' => 2000,
        'Large' => 10000
    };
    /** Objects at or above this plan count are activity records that grow with the org. */
    public static final Integer ACTIVITY_THRESHOLD = 20;
    private static final Double NONE = 0;

    /**
     * The record count of every object of the plan for a size. An activity object always loads at
     * least one record.
     * @param plan the sample-data plan
     * @param size Small, Medium, or Large
     * @return the counts by object
     */
    public static Map<String, Integer> countsFor(PW_SampleDataPlanReader.Plan plan, String size) {
        Integer kept = 0;
        Integer growing = 0;
        for (PW_SampleDataPlanReader.PlanObject planObject : plan.objects) {
            if (grows(planObject)) {
                growing += planObject.count;
            } else {
                kept += planObject.count;
            }
        }
        Double households = 0;
        PW_SampleDataPlanReader.PlanField household = householdField(plan);
        if (household != null) {
            households = plan.objectNamed(ownerOf(plan, household)).count * accountsPerPerson(household.rule);
        }
        Double factor = Math.max(0, TARGETS.get(size) - kept) / (growing + households);
        Map<String, Integer> counts = new Map<String, Integer>();
        for (PW_SampleDataPlanReader.PlanObject planObject : plan.objects) {
            Integer scaled = Math.max(1, roundOf(planObject.count * factor));
            counts.put(planObject.apiName, grows(planObject) ? scaled : planObject.count);
        }
        return counts;
    }

    /**
     * How many records a load of these counts makes: the counts, and the household Accounts the
     * household rule adds for the people (an estimate within a few households).
     * @param plan the sample-data plan
     * @param counts the counts by object
     * @return the total
     */
    public static Integer totalOf(PW_SampleDataPlanReader.Plan plan, Map<String, Integer> counts) {
        Integer total = 0;
        for (Integer count : counts.values()) {
            total += count;
        }
        PW_SampleDataPlanReader.PlanField household = householdField(plan);
        if (household != null) {
            Integer people = counts.get(ownerOf(plan, household));
            total += roundOf((people == null ? 0 : people) * accountsPerPerson(household.rule));
        }
        return total;
    }

    /**
     * Household Accounts the household rule adds for each person: share / average family size,
     * plus everyone outside a family with solo (sizes.ts householdAccountsPerPerson).
     * @param rule the household rule
     * @return the Accounts per person
     */
    @TestVisible
    private static Double accountsPerPerson(Map<String, Object> rule) {
        Double share = PW_SampleDataRules.num(rule, 'share', 0);
        List<Object> size = rule.get('size') == null ? new List<Object>{ 2, 4 } : (List<Object>) rule.get('size');
        Double low = PW_SampleDataRules.decimalOf(size[0]).doubleValue();
        Double high = size.size() > 1 ? PW_SampleDataRules.decimalOf(size[1]).doubleValue() : low;
        Double together = share / ((low + high) / 2);
        Double alone = 1 - share;
        return rule.get('solo') == true ? together + Math.max(NONE, alone) : together;
    }

    private static Integer roundOf(Double value) {
        return Decimal.valueOf(value).round(RoundingMode.HALF_UP).intValue();
    }

    private static Boolean grows(PW_SampleDataPlanReader.PlanObject planObject) {
        return planObject.fixedCount != true && planObject.count >= ACTIVITY_THRESHOLD;
    }

    // The plan's household rule field, if it has one.
    private static PW_SampleDataPlanReader.PlanField householdField(PW_SampleDataPlanReader.Plan plan) {
        for (PW_SampleDataPlanReader.PlanObject planObject : plan.objects) {
            for (PW_SampleDataPlanReader.PlanField field : planObject.fields) {
                if (field.kind == 'household') {
                    return field;
                }
            }
        }
        return null;
    }

    private static String ownerOf(PW_SampleDataPlanReader.Plan plan, PW_SampleDataPlanReader.PlanField field) {
        for (PW_SampleDataPlanReader.PlanObject planObject : plan.objects) {
            if (planObject.fields.contains(field)) {
                return planObject.apiName;
            }
        }
        return null;
    }
}
