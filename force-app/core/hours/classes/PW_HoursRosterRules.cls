/**
 * Shared rules of the Hours roster (HRS-001): statuses, which day a shift is on, how hours are
 * counted and approved, and the Assignment Changed event. Used by PW_HoursRosterService and the
 * classes it hands work to. Touches no data except the event it publishes.
 */
public inherited sharing class PW_HoursRosterRules {
    /** Label key for more than 200 items in one call. */
    public static final String LABEL_TOO_MANY = 'PW_Error_Too_Many';
    /** Label key for a record that does not exist or cannot be seen. */
    public static final String LABEL_NOT_FOUND = 'PW_Error_Not_Found';
    /** Label key for checking out someone who never checked in. */
    public static final String LABEL_NOT_CHECKED_IN = 'PW_Error_Hrs_Not_Checked_In';
    /** Label key for a roster change on a day other than the shift's. */
    public static final String LABEL_NOT_TODAY = 'PW_Error_Hrs_Shift_Not_Today';
    /** Assignment Status: booked. */
    public static final String STATUS_CONFIRMED = 'Confirmed';
    /** Assignment Status: here now. */
    public static final String STATUS_CHECKED_IN = 'Checked In';
    /** Assignment Status: came and left. Also the Shift Status after close-out. */
    public static final String STATUS_COMPLETED = 'Completed';
    /** Assignment Status: did not come. */
    public static final String STATUS_NO_SHOW = 'No Show';
    /** Hours Status while hours wait for approval. */
    public static final String HOURS_PENDING = 'Pending';
    /** The most items one call takes. */
    public static final Integer MAX_ITEMS = 200;

    private static final String HOURS_APPROVED = 'Approved';
    private static final String MODE_AUTOMATIC = 'Automatic';
    private static final String MODE_ORG_DEFAULT = 'Org Default';
    private static final String SETTINGS_RECORD = 'Default';
    private static final Decimal DEFAULT_DAILY_LIMIT = 12;
    private static final Long MILLIS_PER_HOUR = 3600000L;

    /**
     * Refuses a user who may not change Assignments.
     * @throws PW_Exception.NotAuthorizedException when the user lacks edit access
     */
    public static void requireRosterAccess() {
        if (!Schema.SObjectType.PW_Assignment__c.isUpdateable()) {
            throw PW_Exception.notAuthorized('The user may not change assignments');
        }
    }

    /**
     * The time zone a shift's day is read in: the shift's location, else the role's location, else
     * Default Time Zone in Portwood Settings, else the running user's.
     * @param shift the Shift, read with its location and role location time zones
     * @return the IANA time zone
     */
    public static String timeZoneOf(PW_Shift__c shift) {
        String zone = shift.PW_Location__r?.PW_Time_Zone__c;
        if (String.isBlank(zone)) {
            zone = shift.PW_Role__r?.PW_Location__r?.PW_Time_Zone__c;
        }
        if (String.isBlank(zone)) {
            zone = settings()?.PW_Default_Time_Zone__c;
        }
        return String.isBlank(zone) ? UserInfo.getTimeZone().getID() : zone;
    }

    /**
     * How many days the shift's day is from today, in its time zone: 0 today, 1 tomorrow, -1
     * yesterday.
     * @param shift the Shift, read with its start and time zones
     * @return the days from today
     */
    public static Integer daysFromToday(PW_Shift__c shift) {
        String zone = timeZoneOf(shift);
        Date shiftDay = Date.valueOf(shift.PW_Start__c.format('yyyy-MM-dd', zone));
        Date today = Date.valueOf(Datetime.now().format('yyyy-MM-dd', zone));
        return today.daysBetween(shiftDay);
    }

    /**
     * Hours between two times, rounded to hundredths, never below zero or above Most Hours in a
     * Day in Portwood Settings.
     * @param startAt when the person started
     * @param endAt when the person left
     * @return the hours
     */
    public static Decimal hoursBetween(Datetime startAt, Datetime endAt) {
        Decimal hours = Decimal.valueOf(Math.max(0L, endAt.getTime() - startAt.getTime()))
            .divide(MILLIS_PER_HOUR, 2, RoundingMode.HALF_UP);
        return Math.min(hours, settings()?.PW_Daily_Hours_Limit__c ?? DEFAULT_DAILY_LIMIT);
    }

    /**
     * The Hours Status newly recorded hours get: Approved when the program (or, for Org Default,
     * the setting) says Automatic, else Pending.
     * @param programMode the program's Who Approves Hours
     * @return Approved or Pending
     */
    public static String approvalStatus(String programMode) {
        String mode = String.isBlank(programMode) || programMode == MODE_ORG_DEFAULT
            ? settings()?.PW_Hours_Approval_Mode__c
            : programMode;
        return mode == MODE_AUTOMATIC ? HOURS_APPROVED : HOURS_PENDING;
    }

    /**
     * A copy of an Assignment with only the roster fields, ready to save.
     * @param record the changed Assignment
     * @return the copy
     */
    public static PW_Assignment__c writable(PW_Assignment__c record) {
        return new PW_Assignment__c(
            Id = record.Id,
            PW_Status__c = record.PW_Status__c,
            PW_Check_In_Time__c = record.PW_Check_In_Time__c,
            PW_Check_Out_Time__c = record.PW_Check_Out_Time__c,
            PW_Hours__c = record.PW_Hours__c,
            PW_Left_Early__c = record.PW_Left_Early__c,
            PW_Hours_Status__c = record.PW_Hours_Status__c ?? HOURS_PENDING
        );
    }

    /**
     * The Assignment Changed event for a roster change.
     * @param record the Assignment after the change
     * @param oldStatus its status before
     * @param change what happened, such as Checked In or Undone
     * @return the event
     */
    public static PW_Assignment_Changed__e changedEvent(PW_Assignment__c record, String oldStatus, String change) {
        return new PW_Assignment_Changed__e(
            PW_Record_Id__c = record.Id,
            PW_Shift_Id__c = record.PW_Shift__c,
            PW_Contact_Id__c = record.PW_Contact__c,
            PW_Change_Type__c = change,
            PW_Old_Status__c = oldStatus,
            PW_New_Status__c = record.PW_Status__c
        );
    }

    /**
     * Inserts records in user mode, or in system mode for PW_HoursRosterSystem's checked callers.
     * @param records the records; their Ids are set
     * @param mode the caller's access level
     */
    public static void insertAll(List<SObject> records, AccessLevel mode) {
        if (mode == AccessLevel.SYSTEM_MODE) {
            Database.insert(records, AccessLevel.SYSTEM_MODE);
        } else {
            Database.insert(records, AccessLevel.USER_MODE);
        }
    }

    /**
     * Updates records, all or none, in user mode, or in system mode for PW_HoursRosterSystem's
     * checked callers.
     * @param records the records
     * @param mode the caller's access level
     */
    public static void updateAll(List<SObject> records, AccessLevel mode) {
        if (mode == AccessLevel.SYSTEM_MODE) {
            Database.update(records, AccessLevel.SYSTEM_MODE);
        } else {
            Database.update(records, AccessLevel.USER_MODE);
        }
    }

    /**
     * Updates what can be updated and reports the rest, in user mode, or in system mode for
     * PW_HoursRosterSystem's checked callers.
     * @param records the records
     * @param mode the caller's access level
     * @return one result per record
     */
    public static List<Database.SaveResult> updateEach(List<SObject> records, AccessLevel mode) {
        if (mode == AccessLevel.SYSTEM_MODE) {
            return Database.update(records, false, AccessLevel.SYSTEM_MODE);
        }
        return Database.update(records, false, AccessLevel.USER_MODE);
    }

    /**
     * Publishes Assignment Changed events, when there are any.
     * Publishes events, after the transaction commits.
     * @param events the events; none is fine
     */
    public static void publish(List<PW_Assignment_Changed__e> events) {
        if (!events.isEmpty()) {
            EventBus.publish(events);
        }
    }

    /**
     * Trims text and turns blank text into null.
     * @param value the text
     * @return the trimmed text, or null
     */
    public static String blankToNull(String value) {
        return String.isBlank(value) ? null : value.trim();
    }

    /**
     * A validation error with the general "something needs a fix" label.
     * @param detail technical detail for logs
     * @return the exception to throw
     */
    public static PW_Exception invalid(String detail) {
        return PW_Exception.validation(PW_Exception.LABEL_VALIDATION, detail);
    }

    private static PW_Settings__mdt settings() {
        return PW_Settings__mdt.getInstance(SETTINGS_RECORD);
    }
}
