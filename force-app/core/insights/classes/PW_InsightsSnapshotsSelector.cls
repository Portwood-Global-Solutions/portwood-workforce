/**
 * Reads for the nightly Metric Snapshot job, in user mode, flattened into facts: one amount of one
 * measure on one day, for a program and chapter (and a Contact, for counting people). Sources are
 * the assignments, shifts, and approved time entries in a date window, and the Contact counts
 * behind lapsed people and retention. Also reads the snapshots already saved for the periods being
 * rewritten. Every value goes in a bind.
 */
public inherited sharing class PW_InsightsSnapshotsSelector {
    /** The most source rows one read returns, inside the takeSnapshots row budget. */
    public static final Integer MAX_ROWS = 10000;
    /** Measure: places taken on shifts. */
    public static final String FILLED = 'filled';
    /** Measure: places offered on shifts. */
    public static final String PLACES = 'places';
    /** Measure: people who came or did not come (Completed or No Show). */
    public static final String EXPECTED = 'expected';
    /** Measure: no-shows. */
    public static final String NO_SHOWS = 'noShows';
    /** Measure: hours worked. */
    public static final String HOURS = 'hours';
    /** Measure: first shifts completed. */
    public static final String FIRST_SHIFTS = 'firstShifts';
    /** Measure: a person who served (the fact carries the Contact). */
    public static final String PERSON = 'person';
    /** Measure: people whose last shift was the lapse days ago. */
    public static final String LAPSED = 'lapsed';
    /** Measure: people who first served over a year ago. */
    public static final String VETERANS = 'veterans';
    /** Measure: veterans who served within the lapse days. */
    public static final String RETAINED = 'retained';

    private static final String CANCELLED = 'Cancelled';
    private static final String APPROVED = 'Approved';
    private static final String REJECTED = 'Rejected';
    /** What each assignment status counts toward. */
    private static final Map<String, List<String>> MEASURES_BY_STATUS = new Map<String, List<String>>{
        'Confirmed' => new List<String>{ FILLED },
        'Checked In' => new List<String>{ FILLED },
        'Completed' => new List<String>{ FILLED, EXPECTED, HOURS, FIRST_SHIFTS, PERSON },
        'No Show' => new List<String>{ FILLED, EXPECTED, NO_SHOWS }
    };

    /**
     * Reads every fact for the days in a window.
     * @param fromDate the first day
     * @param toDate the last day (the snapshot day)
     * @param lapseDays Days Until Lapsed
     * @return the facts
     */
    public List<Fact> selectFacts(Date fromDate, Date toDate, Integer lapseDays) {
        Datetime startsFrom = Datetime.newInstance(fromDate, Time.newInstance(0, 0, 0, 0));
        Datetime startsBefore = Datetime.newInstance(toDate.addDays(1), Time.newInstance(0, 0, 0, 0));
        List<Fact> facts = new List<Fact>();
        facts.addAll(assignmentFacts(startsFrom, startsBefore));
        facts.addAll(shiftFacts(startsFrom, startsBefore));
        facts.addAll(timeEntryFacts(fromDate, toDate));
        facts.addAll(contactFacts(fromDate, toDate, lapseDays));
        return facts;
    }

    /**
     * Snapshots already saved for some periods, so the job updates them instead of adding copies.
     * @param periodTypes the period types
     * @param periodStarts the period starts
     * @return the saved snapshots
     */
    public List<PW_Metric_Snapshot__c> selectSaved(Set<String> periodTypes, Set<Date> periodStarts) {
        return [
            SELECT Id, PW_Period_Type__c, PW_Period_Start__c, PW_Metric__c, PW_Program__c, PW_Chapter__c
            FROM PW_Metric_Snapshot__c
            WHERE PW_Period_Type__c IN :periodTypes AND PW_Period_Start__c IN :periodStarts
            WITH USER_MODE
            LIMIT :MAX_ROWS
        ];
    }

    private List<Fact> assignmentFacts(Datetime startsFrom, Datetime startsBefore) {
        List<Fact> facts = new List<Fact>();
        for (PW_Assignment__c booking : [
            SELECT
                PW_Contact__c,
                PW_Status__c,
                PW_Hours__c,
                PW_Hours_Status__c,
                PW_First_Shift__c,
                PW_Shift__r.PW_Start__c,
                PW_Shift__r.PW_Role__r.PW_Program__c,
                PW_Shift__r.PW_Role__r.PW_Program__r.PW_Chapter__c
            FROM PW_Assignment__c
            WHERE
                PW_Shift__r.PW_Start__c >= :startsFrom
                AND PW_Shift__r.PW_Start__c < :startsBefore
                AND PW_Shift__r.PW_Status__c != :CANCELLED
                AND PW_Status__c IN :MEASURES_BY_STATUS.keySet()
            WITH USER_MODE
            LIMIT :MAX_ROWS
        ]) {
            for (String measure : MEASURES_BY_STATUS.get(booking.PW_Status__c)) {
                Fact fact = new Fact(booking.PW_Shift__r.PW_Start__c.date(), measure, amountFor(booking, measure));
                fact.programId = booking.PW_Shift__r.PW_Role__r.PW_Program__c;
                fact.chapterId = booking.PW_Shift__r.PW_Role__r.PW_Program__r.PW_Chapter__c;
                fact.contactId = booking.PW_Contact__c;
                facts.add(fact);
            }
        }
        return facts;
    }

    private static Decimal amountFor(PW_Assignment__c booking, String measure) {
        if (measure == HOURS) {
            return booking.PW_Hours_Status__c == REJECTED ? 0 : booking.PW_Hours__c;
        }
        if (measure == FIRST_SHIFTS) {
            return booking.PW_First_Shift__c ? 1 : 0;
        }
        return 1;
    }

    private List<Fact> shiftFacts(Datetime startsFrom, Datetime startsBefore) {
        List<Fact> facts = new List<Fact>();
        for (PW_Shift__c shift : [
            SELECT PW_Start__c, PW_Capacity__c, PW_Role__r.PW_Program__c, PW_Role__r.PW_Program__r.PW_Chapter__c
            FROM PW_Shift__c
            WHERE PW_Start__c >= :startsFrom AND PW_Start__c < :startsBefore AND PW_Status__c != :CANCELLED
            WITH USER_MODE
            LIMIT :MAX_ROWS
        ]) {
            Fact fact = new Fact(shift.PW_Start__c.date(), PLACES, shift.PW_Capacity__c);
            fact.programId = shift.PW_Role__r.PW_Program__c;
            fact.chapterId = shift.PW_Role__r.PW_Program__r.PW_Chapter__c;
            facts.add(fact);
        }
        return facts;
    }

    private List<Fact> timeEntryFacts(Date fromDate, Date toDate) {
        List<Fact> facts = new List<Fact>();
        for (PW_Time_Entry__c entry : [
            SELECT PW_Contact__c, PW_Date__c, PW_Hours__c, PW_Program__c, PW_Chapter__c
            FROM PW_Time_Entry__c
            WHERE PW_Status__c = :APPROVED AND PW_Date__c >= :fromDate AND PW_Date__c <= :toDate
            WITH USER_MODE
            LIMIT :MAX_ROWS
        ]) {
            for (
                Fact fact : new List<Fact>{
                    new Fact(entry.PW_Date__c, HOURS, entry.PW_Hours__c),
                    new Fact(entry.PW_Date__c, PERSON, 1)
                }
            ) {
                fact.programId = entry.PW_Program__c;
                fact.chapterId = entry.PW_Chapter__c;
                fact.contactId = entry.PW_Contact__c;
                facts.add(fact);
            }
        }
        return facts;
    }

    private List<Fact> contactFacts(Date fromDate, Date toDate, Integer lapseDays) {
        List<Fact> facts = new List<Fact>();
        Date fromLastShift = fromDate.addDays(-lapseDays);
        Date toLastShift = toDate.addDays(-lapseDays);
        // People counts cover every Contact, so they run in the job's system mode.
        for (AggregateResult row : PW_MetricSnapshotJob.countByLastShift(fromLastShift, toLastShift)) {
            facts.add(chapterFact(((Date) row.get('lastShift')).addDays(lapseDays), LAPSED, row));
        }
        Date yearAgo = toDate.addYears(-1);
        for (AggregateResult row : PW_MetricSnapshotJob.countServed(yearAgo, null)) {
            facts.add(chapterFact(toDate, VETERANS, row));
        }
        for (AggregateResult row : PW_MetricSnapshotJob.countServed(yearAgo, toLastShift)) {
            facts.add(chapterFact(toDate, RETAINED, row));
        }
        return facts;
    }

    private static Fact chapterFact(Date day, String measure, AggregateResult row) {
        Fact fact = new Fact(day, measure, (Integer) row.get('people'));
        fact.chapterId = (Id) row.get('chapter');
        return fact;
    }

    /**
     * One amount of one measure on one day.
     */
    public inherited sharing class Fact {
        /** The day it happened. */
        public Date day;
        /** The measure: one of the measure constants. */
        public String measure;
        /** The amount. */
        public Decimal amount;
        /** The program, or null. */
        public Id programId;
        /** The chapter, or null. */
        public Id chapterId;
        /** The person, for counting distinct people, or null. */
        public Id contactId;

        /**
         * Builds a fact.
         * @param day the day
         * @param measure the measure
         * @param amount the amount; null counts as 0
         */
        public Fact(Date day, String measure, Decimal amount) {
            this.day = day;
            this.measure = measure;
            this.amount = amount == null ? 0 : amount;
        }
    }
}
