/**
 * The people rule kinds of the sample-data plan (card SET-009): firstName, lastName, fullName,
 * email, phone, company, byAge, guardian, and household, drawn from the word lists in
 * PW_SampleDataPlan as tools/sample-data/generate.ts draws them. Every email is at example.org and
 * every phone number is in the 555-01xx range, so no sample message can reach a real person.
 * Households are in PW_SampleDataHouseholds, guardians and byAge in PW_SampleDataAges.
 */
public with sharing class PW_SampleDataPeople implements PW_SampleDataRules.KindSet {
    /** The domain of every sample email. */
    public static final String EMAIL_DOMAIN = '@example.org';

    /**
     * The value of a people rule.
     * @param draft the record being made
     * @param rule the rule
     * @return the value, or null when the rule sets fields itself or waits for a record's Id
     */
    public Object value(PW_SampleDataRules.Draft draft, Map<String, Object> rule) {
        String kind = (String) rule.get('kind');
        Object result;
        switch on kind {
            when 'firstName' {
                result = pick(draft, 'firstNames');
            }
            when 'lastName' {
                result = pick(draft, 'lastNames');
            }
            when 'fullName' {
                result = pick(draft, 'firstNames') + ' ' + pick(draft, 'lastNames');
            }
            when 'email' {
                String name = pick(draft, 'firstNames') + '.' + pick(draft, 'lastNames');
                result = (name + '.' + (draft.index + 1) + EMAIL_DOMAIN).toLowerCase();
            }
            when 'phone' {
                String line = String.valueOf(draft.random.between(0, 99)).leftPad(2, '0');
                result = '(' + pick(draft, 'areaCodes') + ') 555-01' + line;
            }
            when 'company' {
                result = company(draft);
            }
            when 'household' {
                result = new PW_SampleDataHouseholds(draft).value(rule);
            }
            when 'guardian' {
                result = new PW_SampleDataAges(draft).guardian(rule);
            }
            when else {
                result = new PW_SampleDataAges(draft).byAge(rule);
            }
        }
        return result;
    }

    // Each company in turn, then again with a round number ("Lakeview Bakery 2"), never repeating.
    private static String company(PW_SampleDataRules.Draft draft) {
        List<String> companies = draft.rules.words('companies');
        Set<String> used = draft.rules.usedValues('company:' + draft.planObject.apiName + '.' + draft.field.apiName);
        Integer position = used.size();
        Integer round = position / companies.size();
        String name = companies[Math.mod(position, companies.size())];
        if (round > 0) {
            name += ' ' + (round + 1);
        }
        used.add(name);
        return name;
    }

    private static String pick(PW_SampleDataRules.Draft draft, String listName) {
        return (String) draft.random.pick(draft.rules.words(listName));
    }
}
