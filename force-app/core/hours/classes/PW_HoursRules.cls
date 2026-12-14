/**
 * The hours rules every way of recording hours shares (HRS-015): who approves them, the most hours
 * one person may have on one day, and the hours each person already has on each day. Logged hours
 * (HRS-002) and kiosk check-outs, online (KSK-002) and offline (KSK-008), call it so they apply one
 * rule. The hours that count toward a day are Time Entries on that day and shift hours on a shift
 * that starts that day, leaving out rejected ones.
 */
public inherited sharing class PW_HoursRules {
    /** The Hours Status of hours that need no one's approval. */
    public static final String APPROVED = 'Approved';
    /** The Hours Status of hours that wait for someone to approve them. */
    public static final String PENDING = 'Pending';
    private static final String AUTOMATIC = 'Automatic';
    private static final String ORG_DEFAULT = 'Org Default';
    private static final String REJECTED = 'Rejected';
    private static final Decimal DEFAULT_DAILY_LIMIT = 12;
    private static final String SETTINGS_RECORD = 'Default';
    private static final Integer MAX_ROWS = 2000;
    private static final Long MILLIS_PER_HOUR = 3600000L;
    private static final String PEOPLE_WITH_HOURS =
        'SELECT Id, Name,' +
        ' (SELECT PW_Date__c, PW_Hours__c FROM PW_Time_Entries__r' +
        ' WHERE PW_Date__c >= :fromDay AND PW_Date__c <= :toDay AND PW_Status__c != :rejected),' +
        ' (SELECT PW_Hours__c, PW_Shift__r.PW_Start__c FROM PW_Assignments__r' +
        ' WHERE PW_Hours__c != NULL AND PW_Hours_Status__c != :rejected' +
        ' AND PW_Shift__r.PW_Start__c >= :fromAt AND PW_Shift__r.PW_Start__c < :toAt)' +
        ' FROM Contact WHERE Id IN :contactIds LIMIT :maxRows';

    /**
     * The Hours Status new hours get: the program's Who Approves Hours wins, and Org Default or no
     * program means the setting hoursApprovalMode. Automatic approves them; any other mode leaves
     * them for someone to approve.
     * @param programMode the program's Who Approves Hours, or blank
     * @return Approved or Pending
     */
    public static String hoursStatus(String programMode) {
        String mode = String.isBlank(programMode) || programMode == ORG_DEFAULT
            ? PW_Settings__mdt.getInstance(SETTINGS_RECORD)?.PW_Hours_Approval_Mode__c
            : programMode;
        return mode == AUTOMATIC ? APPROVED : PENDING;
    }

    /**
     * The most hours one person may have on one day: the setting dailyHoursLimit, 12 when unset.
     * @return the daily limit
     */
    public static Decimal dailyLimit() {
        return PW_Settings__mdt.getInstance(SETTINGS_RECORD)?.PW_Daily_Hours_Limit__c ?? DEFAULT_DAILY_LIMIT;
    }

    /**
     * Hours between two times, to two places, never below 0. Not capped: a check-out is capped by
     * HoursByDay.recordCheckOut, which knows the rest of the person's day.
     * @param startAt when the person started
     * @param endAt when the person left
     * @return the hours
     */
    public static Decimal hoursBetween(Datetime startAt, Datetime endAt) {
        return Decimal.valueOf(Math.max(0L, endAt.getTime() - startAt.getTime()))
            .divide(MILLIS_PER_HOUR, 2, RoundingMode.HALF_UP);
    }

    /**
     * The hours the people on some bookings already have on the bookings' days, in one query, not
     * counting what those bookings hold now, so each can be counted again as it is checked out.
     * Reads nothing when no booking has a person.
     * @param bookings Assignments read with PW_Contact__c, PW_Hours__c, PW_Hours_Status__c and
     *        PW_Shift__r.PW_Start__c, before any change
     * @param mode USER_MODE for staff, SYSTEM_MODE for a caller that already checked who may act
     * @return hours by person and day
     */
    public static HoursByDay aroundBookings(List<PW_Assignment__c> bookings, AccessLevel mode) {
        Set<Id> contactIds = new Set<Id>();
        List<Date> days = new List<Date>();
        for (PW_Assignment__c booking : bookings) {
            if (booking.PW_Contact__c != null) {
                contactIds.add(booking.PW_Contact__c);
                days.add(booking.PW_Shift__r.PW_Start__c.date());
            }
        }
        if (contactIds.isEmpty()) {
            return new HoursByDay();
        }
        days.sort();
        PW_DateRangeDto range = new PW_DateRangeDto();
        range.startDate = days[0];
        range.endDate = days[days.size() - 1];
        return hoursByPersonDay(contactIds, range, mode).leaveOut(bookings);
    }

    /**
     * Reads people with the hours that count toward some days, in one query.
     * @param contactIds the people
     * @param days the first and last day
     * @param mode USER_MODE for staff, SYSTEM_MODE for a caller that already checked who may act;
     *        sharing follows the caller, so system mode reads every record only for a PW_*System
     *        (without sharing) caller
     * @return the people with their Name, Time Entries and Assignments in those days
     */
    public static List<Contact> withHoursNear(Set<Id> contactIds, PW_DateRangeDto days, AccessLevel mode) {
        Map<String, Object> binds = new Map<String, Object>{
            'contactIds' => contactIds,
            'fromDay' => days.startDate,
            'toDay' => days.endDate,
            'fromAt' => Datetime.newInstance(days.startDate.addDays(-1), Time.newInstance(0, 0, 0, 0)),
            'toAt' => Datetime.newInstance(days.endDate.addDays(2), Time.newInstance(0, 0, 0, 0)),
            'rejected' => REJECTED,
            'maxRows' => MAX_ROWS
        };
        return (List<Contact>) Database.queryWithBinds(PEOPLE_WITH_HOURS, binds, mode);
    }

    /**
     * The hours each person already has on each day, in one query.
     * @param contactIds the people
     * @param days the first and last day
     * @param mode USER_MODE for staff, SYSTEM_MODE for a caller that already checked who may act
     * @return hours by person and day
     */
    public static HoursByDay hoursByPersonDay(Set<Id> contactIds, PW_DateRangeDto days, AccessLevel mode) {
        return hoursByPersonDay(withHoursNear(contactIds, days, mode));
    }

    /**
     * The hours each person already has on each day, from people read with withHoursNear.
     * @param people the people with their Time Entries and Assignments
     * @return hours by person and day
     */
    public static HoursByDay hoursByPersonDay(List<Contact> people) {
        HoursByDay byDay = new HoursByDay();
        for (Contact person : people) {
            for (PW_Time_Entry__c entry : person.PW_Time_Entries__r) {
                byDay.add(person.Id, entry.PW_Date__c, entry.PW_Hours__c);
            }
            for (PW_Assignment__c booking : person.PW_Assignments__r) {
                byDay.add(person.Id, booking.PW_Shift__r.PW_Start__c.date(), booking.PW_Hours__c);
            }
        }
        return byDay;
    }

    /**
     * The hours each person has on each day, and how many more fit under the daily limit.
     */
    public class HoursByDay {
        private final Map<String, Decimal> hours = new Map<String, Decimal>();
        private final Map<Id, Decimal> counted = new Map<Id, Decimal>();
        private final Decimal dailyLimit = PW_HoursRules.dailyLimit();

        /**
         * Whether more hours fit in a person's day without passing the daily limit.
         * @param contactId the person
         * @param day the day
         * @param more the new hours
         * @return true when they fit
         */
        public Boolean fitsInDay(Id contactId, Date day, Decimal more) {
            return hoursThatFit(contactId, day, more) == (more ?? 0);
        }

        /**
         * As many of the new hours as fit in a person's day, never less than 0.
         * @param contactId the person
         * @param day the day
         * @param more the new hours
         * @return the hours that fit
         */
        public Decimal hoursThatFit(Id contactId, Date day, Decimal more) {
            Decimal room = Math.max(0, dailyLimit - (hours.get(dayKey(contactId, day)) ?? 0));
            return Math.min(more ?? 0, room);
        }

        /**
         * Counts hours toward a person's day; negative hours take back hours counted before.
         * @param contactId the person
         * @param day the day
         * @param more the hours
         */
        public void add(Id contactId, Date day, Decimal more) {
            String key = dayKey(contactId, day);
            hours.put(key, (hours.get(key) ?? 0) + (more ?? 0));
        }

        /**
         * Sets a check-out's hours and Hours Status: as many hours as fit in the person's day, with
         * the status given, or, when they had to be cut, Pending for a coordinator to review.
         * @param booking the Assignment checked out, with PW_Contact__c and PW_Shift__r.PW_Start__c
         * @param worked the hours between check-in and check-out
         * @param status the Hours Status from hoursStatus
         */
        public void recordCheckOut(PW_Assignment__c booking, Decimal worked, String status) {
            Date day = booking.PW_Shift__r.PW_Start__c.date();
            Decimal fit = hoursThatFit(booking.PW_Contact__c, day, worked);
            booking.PW_Hours__c = fit;
            booking.PW_Hours_Status__c = fit < (worked ?? 0) ? PENDING : status;
            add(booking.PW_Contact__c, day, fit);
            counted.put(booking.Id, (counted.get(booking.Id) ?? 0) + fit);
        }

        /**
         * Stops counting what some bookings hold now, so recordCheckOut can count them again.
         * @param bookings Assignments as read, before any change
         * @return this, to chain
         */
        public HoursByDay leaveOut(List<PW_Assignment__c> bookings) {
            for (PW_Assignment__c booking : bookings) {
                if (booking.PW_Contact__c != null && booking.PW_Hours_Status__c != REJECTED) {
                    add(booking.PW_Contact__c, booking.PW_Shift__r.PW_Start__c.date(), -(booking.PW_Hours__c ?? 0));
                }
            }
            return this;
        }

        /**
         * Takes back the hours recordCheckOut counted for a booking, when its check-out is undone.
         * @param booking the Assignment
         */
        public void takeBack(PW_Assignment__c booking) {
            Decimal hoursCounted = counted.remove(booking.Id) ?? 0;
            add(booking.PW_Contact__c, booking.PW_Shift__r.PW_Start__c.date(), -hoursCounted);
        }

        private String dayKey(Id contactId, Date day) {
            return contactId + '|' + day;
        }
    }
}
