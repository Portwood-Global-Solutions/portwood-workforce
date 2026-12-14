/**
 * The deterministic score for one person on one shift (no AI). Five parts add up to at most 100:
 * - skills, up to 40: each skill the role wants counts its level (Beginner 1 to Expert 4 of 4),
 *   and Important skills count twice. A role that wants no skills gives everyone 40.
 * - availability, up to 20: 20 when a saved time covers the whole shift, 10 when it covers part.
 * - distance, up to 15: 15 within 5 km, 10 within 15 km, 5 within 40 km; 0 farther or unknown.
 * - reliability, up to 15: the Reliability Score (0 to 100) scaled to 15; 8 when it is blank.
 * - recency, up to 10: 10 when they served in the last 30 days, 7 in 90, 4 in 180, 2 before that,
 *   0 never.
 * Times are the shift location's local times.
 */
public inherited sharing class PW_MatchingRankingScorer {
    private static final List<String> DAYS = new List<String>{
        'Monday',
        'Tuesday',
        'Wednesday',
        'Thursday',
        'Friday',
        'Saturday',
        'Sunday'
    };
    private static final Map<String, Decimal> LEVELS = new Map<String, Decimal>{
        'Beginner' => 0.25,
        'Intermediate' => 0.5,
        'Advanced' => 0.75,
        'Expert' => 1
    };
    private static final Date MONDAY = Date.newInstance(1900, 1, 1);
    private static final String BLOCKED_BUSY = 'PW_Error_Asg_Overlap';
    private static final String BLOCKED_STATUS = 'PW_Error_Asg_Not_Eligible';

    /** The shift's day of the week where it happens, such as Saturday. */
    public final String day;
    /** The skills the role wants, and how much each counts. */
    public final Map<Id, Integer> skillWeights = new Map<Id, Integer>();

    private final Id shiftId;
    private final Datetime startsAt;
    private final Datetime endsAt;
    private final Date localDate;
    private final Time startTime;
    private final Time endTime;
    private final Location place;

    /**
     * Sets up the scorer for one shift.
     * @param shift the shift, from PW_MatchingRankingSelector.selectShift
     * @param roleSkills the role's wanted skills
     */
    public PW_MatchingRankingScorer(PW_Shift__c shift, List<PW_Role_Skill__c> roleSkills) {
        PW_Location__c site = shift.PW_Location__r == null ? shift.PW_Role__r?.PW_Location__r : shift.PW_Location__r;
        String zone = site?.PW_Time_Zone__c == null ? UserInfo.getTimeZone().getID() : site.PW_Time_Zone__c;
        shiftId = shift.Id;
        startsAt = shift.PW_Start__c;
        endsAt = shift.PW_End__c == null ? shift.PW_Start__c : shift.PW_End__c;
        localDate = Date.valueOf(shift.PW_Start__c.format('yyyy-MM-dd', zone));
        startTime = PW_MatchingRankingPoints.clock(shift.PW_Start__c, zone);
        endTime = localDate == Date.valueOf(endsAt.format('yyyy-MM-dd', zone))
            ? PW_MatchingRankingPoints.clock(endsAt, zone)
            : Time.newInstance(23, 59, 59, 0);
        // 1 January 1900 was a Monday, so this needs no locale.
        day = DAYS[Math.mod(MONDAY.daysBetween(localDate), 7)];
        place = site?.PW_Geolocation__Latitude__s == null
            ? null
            : Location.newInstance(site.PW_Geolocation__Latitude__s, site.PW_Geolocation__Longitude__s);
        for (PW_Role_Skill__c wanted : roleSkills) {
            skillWeights.put(wanted.PW_Skill__c, wanted.PW_Importance__c == 'Important' ? 2 : 1);
        }
    }

    /**
     * Scores one person.
     * @param person a person from PW_MatchingRankingSelector, with skills and availability
     * @param busy the people whose time is already taken
     * @return the person's score, with each part
     */
    public PW_MatchCandidateDto score(Contact person, Set<Id> busy) {
        PW_MatchCandidateDto candidate = new PW_MatchCandidateDto();
        candidate.contactId = person.Id;
        candidate.name = person.Name;
        candidate.skillScore = skillScore(person.PW_Skills__r);
        candidate.availabilityScore = availabilityScore(person.PW_Availability__r);
        candidate.distanceKm = distanceKm(person);
        candidate.distanceScore = PW_MatchingRankingPoints.distanceScore(candidate.distanceKm);
        candidate.reliabilityScore = PW_MatchingRankingPoints.reliability(person.PW_Reliability_Score__c);
        candidate.lastServedOn = person.PW_Last_Shift_Date__c;
        candidate.recencyScore = PW_MatchingRankingPoints.recencyScore(person.PW_Last_Shift_Date__c);
        candidate.score =
            candidate.skillScore +
            candidate.availabilityScore +
            candidate.distanceScore +
            candidate.reliabilityScore +
            candidate.recencyScore;
        candidate.blockedReason = busy.contains(person.Id)
            ? BLOCKED_BUSY
            : (person.PW_Volunteer_Status__c == 'Active' ? null : BLOCKED_STATUS);
        candidate.eligible = candidate.blockedReason == null;
        return candidate;
    }

    /**
     * The people whose time is taken during this shift: booked on it, or on another shift that
     * overlaps it. Matches PW_MatchingRankingSelector.selectBusy, worked out in memory so many shifts
     * share one read of bookings.
     * @param bookings bookings that hold time, from PW_MatchingRankingSelector.selectBookings
     * @return the busy people's Ids
     */
    public Set<Id> busyAmong(List<PW_Assignment__c> bookings) {
        Set<Id> busy = new Set<Id>();
        for (PW_Assignment__c booking : bookings) {
            Datetime bookedEnd = booking.PW_Shift__r?.PW_End__c;
            Boolean overlaps = bookedEnd != null && booking.PW_Shift__r.PW_Start__c < endsAt && bookedEnd > startsAt;
            if (booking.PW_Shift__c == shiftId || overlaps) {
                busy.add(booking.PW_Contact__c);
            }
        }
        return busy;
    }

    private Integer skillScore(List<PW_Volunteer_Skill__c> held) {
        if (skillWeights.isEmpty()) {
            return 40;
        }
        Decimal earned = 0;
        for (PW_Volunteer_Skill__c skill : held) {
            if (!skillWeights.containsKey(skill.PW_Skill__c)) {
                continue;
            }
            Decimal level = LEVELS.get(skill.PW_Level__c);
            earned += skillWeights.get(skill.PW_Skill__c) * (level == null ? LEVELS.get('Beginner') : level);
        }
        Decimal possible = 0;
        for (Integer weight : skillWeights.values()) {
            possible += weight;
        }
        return (Integer) Math.round(Math.min(earned, possible) * 40 / possible);
    }

    private Integer availabilityScore(List<PW_Availability__c> windows) {
        Integer best = 0;
        for (PW_Availability__c window : windows) {
            if (
                onThisDay(window) &&
                inEffect(window) &&
                window.PW_Start_Time__c < endTime &&
                window.PW_End_Time__c > startTime
            ) {
                Boolean whole = window.PW_Start_Time__c <= startTime && window.PW_End_Time__c >= endTime;
                best = Math.max(best, whole ? 20 : 10);
            }
        }
        return best;
    }

    // One read of availability serves many shifts, so a window counts only on its own day.
    private Boolean onThisDay(PW_Availability__c window) {
        return window.PW_Day_Of_Week__c == null || window.PW_Day_Of_Week__c == day;
    }

    private Boolean inEffect(PW_Availability__c window) {
        return (window.PW_Effective_From__c == null || window.PW_Effective_From__c <= localDate) &&
            (window.PW_Effective_To__c == null ||
            window.PW_Effective_To__c >= localDate);
    }

    private Decimal distanceKm(Contact person) {
        if (place == null || person.MailingLatitude == null || person.MailingLongitude == null) {
            return null;
        }
        Location home = Location.newInstance(person.MailingLatitude, person.MailingLongitude);
        return Decimal.valueOf(Location.getDistance(place, home, 'km')).setScale(1);
    }
}
