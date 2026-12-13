/**
 * The place rule kinds of the sample-data plan (card SET-009): street, city, state, postalCode, geo,
 * timeZone, ip, and userAgent, drawn from the word lists in PW_SampleDataPlan as
 * tools/sample-data/generate.ts draws them. Postal codes are below 00500, which no real place uses.
 */
public with sharing class PW_SampleDataPlaces implements PW_SampleDataRules.KindSet {
    /**
     * The value of a place rule. A geo rule sets the location's latitude and longitude on the record
     * itself and gives null.
     * @param draft the record being made
     * @param rule the rule
     * @return the value, or null for geo
     */
    public Object value(PW_SampleDataRules.Draft draft, Map<String, Object> rule) {
        String kind = (String) rule.get('kind');
        PW_SampleDataRandom random = draft.random;
        Object result;
        switch on kind {
            when 'street' {
                result = random.between(100, 9899) + ' ' + pick(draft, 'streets');
            }
            when 'city' {
                result = pick(draft, 'towns');
            }
            when 'state' {
                result = pick(draft, 'states');
            }
            when 'postalCode' {
                result = '00' + random.between(100, 499);
            }
            when 'timeZone' {
                result = pick(draft, 'timeZones');
            }
            when 'ip' {
                result = pick(draft, 'ipPrefixes') + '.' + random.between(1, 254);
            }
            when 'userAgent' {
                result = pick(draft, 'userAgents');
            }
            when else {
                putLocation(draft);
            }
        }
        return result;
    }

    // A point near Chicago, as the sample-data tool makes, on the location field's two parts.
    private void putLocation(PW_SampleDataRules.Draft draft) {
        String base = draft.field.apiName.removeEnd('__c');
        draft.record.put(base + '__Latitude__s', near(41.8, draft.random));
        draft.record.put(base + '__Longitude__s', near(-87.7, draft.random));
    }

    private static Decimal near(Decimal center, PW_SampleDataRandom random) {
        Decimal offset = (Decimal.valueOf(random.next()) - 0.5) * 0.4;
        return (center + offset).setScale(6, RoundingMode.HALF_UP);
    }

    private static String pick(PW_SampleDataRules.Draft draft, String listName) {
        return (String) draft.random.pick(draft.rules.words(listName));
    }
}
