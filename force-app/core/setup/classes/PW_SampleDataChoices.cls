/** list, pick, picks, number, picklist coverage, and listed names. */
public with sharing class PW_SampleDataChoices implements PW_SampleDataRules.KindSet {
    /**
     * The value of a list, pick, picks, or number rule.
     * @param draft the record being made
     * @param rule the rule
     * @return the value, or null when there is nothing to choose from
     */
    public Object value(PW_SampleDataRules.Draft draft, Map<String, Object> rule) {
        String kind = (String) rule.get('kind');
        if (kind == 'number') {
            Double low = PW_SampleDataRules.num(rule, 'min', 0);
            Double high = PW_SampleDataRules.num(rule, 'max', 10);
            return Decimal.valueOf(low + draft.random.next() * (high - low))
                .setScale(PW_SampleDataRules.num(rule, 'scale', 0).intValue());
        }
        List<String> values = rule.containsKey('values')
            ? PW_SampleDataRules.strings(rule.get('values'))
            : draft.field.values;
        if (values.isEmpty()) {
            return null;
        }
        if (kind == 'list') {
            if (rule.get('unique') == true) {
                return values[Math.mod(draft.index, values.size())];
            }
            return draft.random.pick(values);
        }
        if (kind == 'pick') {
            return draft.random.weighted(values, (List<Object>) rule.get('weights'));
        }
        return picks(draft, rule, values);
    }

    // One to max values of a multi-select picklist, in the picklist's order.
    private String picks(PW_SampleDataRules.Draft draft, Map<String, Object> rule, List<String> values) {
        Integer count = draft.random.between(
            1,
            Math.min(PW_SampleDataRules.num(rule, 'max', 2).intValue(), values.size())
        );
        Set<String> chosen = new Set<String>();
        while (chosen.size() < count) {
            chosen.add((String) draft.random.pick(values));
        }
        List<String> inOrder = new List<String>();
        for (String value : values) {
            if (chosen.contains(value)) {
                inOrder.add(value);
            }
        }
        return String.join(inOrder, ';');
    }

    /**
     * The first records take each picklist value in turn, so every value shows up at least once.
     * @param draft the record being made, with the field being filled
     * @return the value for this record, or null once every value has been used
     */
    public Object coverage(PW_SampleDataRules.Draft draft) {
        PW_SampleDataPlanReader.PlanField field = draft.field;
        if (field.kind != 'pick' || field.systemManaged || field.values.isEmpty()) {
            return null;
        }
        List<Object> weights = (List<Object>) field.rule.get('weights');
        List<String> shown = new List<String>();
        for (Integer at = 0; at < field.values.size(); at++) {
            if (weights == null || weights.size() <= at || PW_SampleDataRules.decimalOf(weights[at]) > 0) {
                shown.add(field.values[at]);
            }
        }
        return draft.index < shown.size() ? shown[draft.index] : null;
    }

    /**
     * A Text name: a list rule takes each value in turn, then adds a round number.
     * @param draft the record being made
     * @param rule the Name rule
     * @return the name
     */
    public Object name(PW_SampleDataRules.Draft draft, Map<String, Object> rule) {
        List<String> values = PW_SampleDataRules.strings(rule.get('values'));
        if (rule.get('kind') != 'list' || values.isEmpty()) {
            return draft.rules.valueOf(draft, rule);
        }
        Integer round = draft.index / values.size();
        String base = values[Math.mod(draft.index, values.size())];
        return round == 0 ? base : base + ' ' + (round + 1);
    }
}
