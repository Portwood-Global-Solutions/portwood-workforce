/**
 * Checks the shape of a Safety request before anything is read (INC-001): required answers,
 * picklist values, lengths, Id types, and date ranges. Touches no data.
 */
public inherited sharing class PW_IncidentsSafetyChecks {
    /** The longest What Happened, What Was Done, or follow-up note, and all notes together. */
    public static final Integer TEXT_MAX = 32768;
    /** A report may say it happened this many minutes from now, for clock drift. */
    private static final Integer FUTURE_GRACE_MINUTES = 5;
    private static final Datetime EARLIEST = Datetime.newInstanceGmt(1900, 1, 1);
    private static final Datetime LATEST = Datetime.newInstanceGmt(4000, 1, 1);

    /**
     * Checks a report: when it happened (not in the future), its type, severity, and whether anyone
     * was hurt, what happened, and that each Id names the right kind of record.
     * @param draft the Report an incident wizard's answers
     * @throws PW_Exception.ValidationException when an answer needs a fix
     */
    public static void checkDraft(PW_IncidentDraftDto draft) {
        if (draft?.occurredAt == null || draft.occurredAt > Datetime.now().addMinutes(FUTURE_GRACE_MINUTES)) {
            throw invalid('A report needs when it happened, and not in the future');
        }
        requireValue(draft.kind, PW_Incident__c.PW_Incident_Type__c);
        requireValue(draft.severity, PW_Incident__c.PW_Severity__c);
        requireValue(draft.anyoneHurt, PW_Incident__c.PW_Anyone_Hurt__c);
        if (String.isBlank(draft.description)) {
            throw invalid('A report needs what happened');
        }
        checkLength(draft.description);
        checkLength(draft.whatWasDone);
        requireType(draft.shiftId, PW_Shift__c.SObjectType);
        requireType(draft.eventId, PW_Event__c.SObjectType);
        requireType(draft.locationId, PW_Location__c.SObjectType);
        requireType(draft.involvedContactId, Contact.SObjectType);
    }

    /**
     * Checks a follow-up: an incident, a status, a known outcome, and a note that fits.
     * @param followUp the safety officer's follow-up
     * @throws PW_Exception.ValidationException when an answer needs a fix
     */
    public static void checkUpdate(PW_IncidentUpdateDto followUp) {
        if (followUp?.incidentId == null) {
            throw invalid('A follow-up needs an incident');
        }
        requireValue(followUp.status, PW_Incident__c.PW_Status__c);
        if (String.isNotBlank(followUp.outcome)) {
            requireValue(followUp.outcome, PW_Incident__c.PW_Outcome__c);
        }
        checkLength(followUp.followUpNote);
    }

    /**
     * The values to filter on: every value when none are picked, else the picked ones.
     * @param picked the picked values, or null
     * @param field the picklist
     * @return the values
     * @throws PW_Exception.ValidationException when a picked value is not in the picklist
     */
    public static Set<String> filterValues(List<String> picked, SObjectField field) {
        Set<String> allowed = allowedValues(field);
        if (picked == null || picked.isEmpty()) {
            return allowed;
        }
        Set<String> values = new Set<String>(picked);
        if (!allowed.containsAll(values)) {
            throw invalid('A filter value is not one of the choices');
        }
        return values;
    }

    /**
     * The first moment of a range, in the caller's time zone.
     * @param range the range; its dates may be blank
     * @return the start, or the earliest time when there is none
     * @throws PW_Exception.ValidationException when the range ends before it starts
     */
    public static Datetime rangeStart(PW_DateRangeDto range) {
        if (range.endDate < range.startDate) {
            throw invalid('The date range ends before it starts');
        }
        return range.startDate == null ? EARLIEST : Datetime.newInstance(range.startDate, Time.newInstance(0, 0, 0, 0));
    }

    /**
     * The moment after a range ends, in the caller's time zone.
     * @param range the range; its dates may be blank
     * @return the end (exclusive), or the latest time when there is none
     */
    public static Datetime rangeEnd(PW_DateRangeDto range) {
        return range.endDate == null
            ? LATEST
            : Datetime.newInstance(range.endDate.addDays(1), Time.newInstance(0, 0, 0, 0));
    }

    /**
     * The trimmed text, or null when blank.
     * @param value the text
     * @return the text, or null
     */
    public static String blankToNull(String value) {
        return String.isBlank(value) ? null : value.trim();
    }

    /**
     * A validation error with the plain-language "something needs a fix" message.
     * @param detail what is wrong, for the log
     * @return the exception to throw
     */
    public static PW_Exception invalid(String detail) {
        return PW_Exception.validation(PW_Exception.LABEL_VALIDATION, detail);
    }

    private static void requireValue(String value, SObjectField field) {
        if (!allowedValues(field).contains(value)) {
            throw invalid('An answer is not one of the choices');
        }
    }

    private static void requireType(Id value, SObjectType expected) {
        if (value != null && value.getSobjectType() != expected) {
            throw invalid('An Id names the wrong kind of record');
        }
    }

    private static void checkLength(String value) {
        if (value?.length() > TEXT_MAX) {
            throw invalid('An answer is too long');
        }
    }

    private static Set<String> allowedValues(SObjectField field) {
        Set<String> values = new Set<String>();
        for (Schema.PicklistEntry entry : field.getDescribe().getPicklistValues()) {
            if (entry.isActive()) {
                values.add(entry.getValue());
            }
        }
        return values;
    }
}
