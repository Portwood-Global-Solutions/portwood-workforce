/**
 * A small seeded random number generator: mulberry32 over an FNV-1a hash of the seed text, the
 * same one the sample-data tool uses (tools/generators/model/random.ts), so the same seed text
 * always gives the same numbers.
 */
public with sharing class PW_SampleDataRandom {
    private final Long uint32Mask = 4294967295L;
    private final Double twoTo32 = 4294967296.0;
    private Integer current;

    /**
     * A stream for a seed text.
     * @param seedText the seed text
     */
    public PW_SampleDataRandom(String seedText) {
        Integer hash = -2128831035;
        for (Integer at = 0; at < seedText.length(); at++) {
            hash = (hash ^ seedText.charAt(at)) * 16777619;
        }
        current = hash;
    }

    /**
     * The next number.
     * @return a number from 0 up to, not including, 1
     */
    public Double next() {
        current += 1831565813;
        Integer t = current;
        t = (t ^ (t >>> 15)) * (t | 1);
        t ^= t + (t ^ (t >>> 7)) * (t | 61);
        Long unsigned = ((Long) (t ^ (t >>> 14))) & uint32Mask;
        return unsigned / twoTo32;
    }

    /**
     * A whole number from low to high, both included.
     * @param low the smallest
     * @param high the largest
     * @return the number
     */
    public Integer between(Integer low, Integer high) {
        return low + Math.floor(next() * (high - low + 1)).intValue();
    }

    /**
     * True with a chance of p.
     * @param p the chance, from 0 to 1
     * @return true or false
     */
    public Boolean chance(Double p) {
        return next() < p;
    }

    /**
     * One item of a list.
     * @param items the list, not empty
     * @return the item
     */
    public Object pick(List<Object> items) {
        return items[Math.floor(next() * items.size()).intValue()];
    }

    /**
     * One item, with a weight for each (no weights, or the wrong number: equal chances).
     * @param items the list, not empty
     * @param weights a number for each item
     * @return the item
     */
    public Object weighted(List<Object> items, List<Object> weights) {
        if (weights == null || weights.size() != items.size()) {
            return pick(items);
        }
        Double total = 0;
        for (Object weight : weights) {
            total += PW_SampleDataRules.decimalOf(weight).doubleValue();
        }
        Double roll = next() * total;
        for (Integer at = 0; at < items.size(); at++) {
            roll -= PW_SampleDataRules.decimalOf(weights[at]).doubleValue();
            if (roll < 0) {
                return items[at];
            }
        }
        return pick(items);
    }
}
