/** date, datetime, and time count from today; offset counts from another field of the record. */
public with sharing class PW_SampleDataTimes implements PW_SampleDataRules.KindSet {
    private final Integer minutesADay = 1440;

    /**
     * The value of a date, datetime, time, or offset rule.
     * @param draft the record being made
     * @param rule the rule
     * @return the value
     */
    public Object value(PW_SampleDataRules.Draft draft, Map<String, Object> rule) {
        String kind = (String) rule.get('kind');
        PW_SampleDataRandom random = draft.random;
        if (kind == 'date') {
            List<Integer> days = range(rule, 'days', new List<Integer>{ -30, 30 });
            return draft.rules.today.addDays(random.between(days[0], days[1]));
        }
        if (kind == 'datetime') {
            List<Integer> days = range(rule, 'days', new List<Integer>{ -30, 30 });
            List<Integer> hours = range(rule, 'hours', new List<Integer>{ 9, 17 });
            Date day = draft.rules.today.addDays(random.between(days[0], days[1]));
            Integer hour = random.between(hours[0], hours[1]);
            Integer minute = (Integer) random.pick(new List<Object>{ 0, 30 });
            return Datetime.newInstance(day, Time.newInstance(hour, minute, 0, 0));
        }
        if (kind == 'time') {
            List<Integer> hours = range(rule, 'hours', new List<Integer>{ 8, 17 });
            Integer minute = (Integer) random.pick(new List<Object>{ 0, 30 });
            return Time.newInstance(random.between(hours[0], hours[1]), minute, 0, 0);
        }
        return offset(draft, rule);
    }

    // offset: the `from` field plus a number of minutes, hours, or days.
    private Object offset(PW_SampleDataRules.Draft draft, Map<String, Object> rule) {
        Object base = draft.record.get((String) rule.get('from'));
        String unit = rule.containsKey('minutes') ? 'minutes' : rule.containsKey('hours') ? 'hours' : 'days';
        List<Integer> spread = range(rule, unit, new List<Integer>{ 1, 1 });
        Integer size = unit == 'minutes' ? 1 : unit == 'hours' ? 60 : minutesADay;
        Integer minutes = draft.random.between(spread[0], spread[1]) * size;
        if (base instanceof Time) {
            return ((Time) base).addMinutes(minutes);
        }
        if (base instanceof Datetime) {
            Datetime moved = ((Datetime) base).addMinutes(minutes);
            if (draft.field.type == 'Date') {
                return moved.date();
            }
            return moved;
        }
        if (base instanceof Date) {
            return ((Date) base).addDays(minutes / minutesADay);
        }
        return null;
    }

    // A [low, high] pair from a rule, or the fallback.
    private List<Integer> range(Map<String, Object> rule, String key, List<Integer> fallback) {
        List<Object> pair = (List<Object>) rule.get(key);
        if (pair == null || pair.size() != 2) {
            return fallback;
        }
        return new List<Integer>{
            PW_SampleDataRules.decimalOf(pair[0]).intValue(),
            PW_SampleDataRules.decimalOf(pair[1]).intValue()
        };
    }
}
