/**
 * Names of household Accounts for the sample-data household rule (card SET-009): a family household
 * never repeats a name, and a household of one takes its person's name as it is, as
 * tools/sample-data/households.ts names them.
 */
public with sharing class PW_SampleDataHouseholdNames {
    private static final Pattern PLACEHOLDER = Pattern.compile('\\{(\\w+)\\}');
    private static final Integer MOST_TRIES = 1000;
    private static final Integer JOIN_AFTER = 20;

    private final PW_SampleDataRules.Draft draft;
    private final PW_SampleDataRules rules;

    /**
     * Names for one household manager.
     * @param draft the manager being made
     */
    public PW_SampleDataHouseholdNames(PW_SampleDataRules.Draft draft) {
        this.draft = draft;
        this.rules = draft.rules;
    }

    /**
     * A family household's name, never used before: the manager's name fields are drawn again until
     * the name is new, and after JOIN_AFTER tries two draws are joined ("Rivera-Chen").
     * @param template the household rule's accountName, such as {LastName} Household
     * @param accountType the household object
     * @return the name
     */
    public String familyName(String template, String accountType) {
        Set<String> used = rules.usedValues('household:' + accountType);
        List<String> names = placeholders(template);
        Map<String, Object> first = new Map<String, Object>();
        for (String name : names) {
            first.put(name, draft.record.get(name));
        }
        for (Integer attempt = 0; attempt < MOST_TRIES; attempt++) {
            if (attempt > 0) {
                drawAgain(names, first, attempt);
            }
            String accountName = render(template);
            if (used.add(accountName)) {
                return accountName;
            }
        }
        throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'No new household name is left');
    }

    private void drawAgain(List<String> names, Map<String, Object> first, Integer attempt) {
        PW_SampleDataPlanReader.PlanField household = draft.field;
        PW_SampleDataRandom householdRandom = draft.random;
        for (PW_SampleDataPlanReader.PlanField field : draft.planObject.fields) {
            if (names.contains(field.apiName)) {
                draft.field = field;
                draft.random = rules.random(
                    draft.planObject.apiName + '.' + field.apiName + '.again' + attempt,
                    draft.index
                );
                String value = String.valueOf(rules.valueOf(draft, field.rule));
                if (attempt >= JOIN_AFTER) {
                    value = String.valueOf(first.get(field.apiName)) + '-' + value;
                }
                draft.record.put(field.apiName, value.left(field.length == null ? 80 : field.length));
            }
        }
        draft.field = household;
        draft.random = householdRandom;
    }

    /**
     * The template with the draft's field values in place of its {Field} names.
     * @param template the template, such as {LastName} Household
     * @return the name
     */
    public String render(String template) {
        Matcher found = PLACEHOLDER.matcher(template);
        String result = template;
        while (found.find()) {
            Object value = draft.record.get(found.group(1));
            result = result.replace(found.group(0), value == null ? '' : String.valueOf(value));
        }
        return result.trim();
    }

    /**
     * The {Field} names in a template.
     * @param template the template
     * @return the field names
     */
    public static List<String> placeholders(String template) {
        List<String> names = new List<String>();
        Matcher found = PLACEHOLDER.matcher(template);
        while (found.find()) {
            names.add(found.group(1));
        }
        return names;
    }

    /**
     * A text setting of a rule, or a default.
     * @param rule the rule
     * @param key the setting
     * @param fallback the default
     * @return the text
     */
    public static String ruleText(Map<String, Object> rule, String key, String fallback) {
        Object value = rule.get(key);
        return value == null ? fallback : String.valueOf(value);
    }
}
