/**
 * The fixed point tables of the matching score (see PW_MatchingRankingScorer for the whole rule).
 */
public inherited sharing class PW_MatchingRankingPoints {
    /**
     * Distance points: 15 within 5 km, 10 within 15 km, 5 within 40 km, else 0.
     * @param km the distance, or null when unknown
     * @return the points
     */
    public static Integer distanceScore(Decimal km) {
        Integer points = 0;
        if (km != null) {
            points = km <= 5 ? 15 : (km <= 15 ? 10 : (km <= 40 ? 5 : 0));
        }
        return points;
    }

    /**
     * Recency points: 10 within 30 days, 7 within 90, 4 within 180, 2 before that, 0 never.
     * @param lastServed the last shift date, or null
     * @return the points
     */
    public static Integer recencyScore(Date lastServed) {
        Integer days = lastServed == null ? null : lastServed.daysBetween(Date.today());
        Integer points = 0;
        if (days != null) {
            points = days <= 30 ? 10 : (days <= 90 ? 7 : (days <= 180 ? 4 : 2));
        }
        return points;
    }

    /**
     * Reliability points: the Reliability Score (0 to 100) scaled to 15, or 8 when it is blank.
     * @param reliability the score, or null
     * @return the points
     */
    public static Integer reliability(Decimal reliability) {
        return reliability == null ? 8 : (Integer) Math.round(Math.min(100, Math.max(0, reliability)) * 15 / 100);
    }

    /**
     * The wall-clock time of a moment in a time zone.
     * @param moment the moment
     * @param zone the time zone Id, such as America/Chicago
     * @return the local time, to the minute
     */
    public static Time clock(Datetime moment, String zone) {
        List<String> parts = moment.format('HH:mm', zone).split(':');
        return Time.newInstance(Integer.valueOf(parts[0]), Integer.valueOf(parts[1]), 0, 0);
    }
}
