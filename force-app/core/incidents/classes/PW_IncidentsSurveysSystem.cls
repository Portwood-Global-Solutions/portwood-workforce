/**
 * The Surveys part's reads and writes that cannot run as the caller (INC-002).
 *
 * Without sharing, in system mode, because:
 * - volunteers list and answer their surveys from the portal as the site guest user, who has no
 *   object access; the generated PW_GuestIncidentsResource resolves the session first, and every
 *   query here is filtered to the resolved Contact;
 * - the hourly invite job reads every finished shift and event and stamps Survey Sent On, whoever
 *   owns them.
 * Nothing here decides who may act; each method's caller has already checked.
 */
public without sharing class PW_IncidentsSurveysSystem {
    /** The Assignment status of someone who came and was checked out. */
    public static final String COMPLETED = 'Completed';
    /** The Registration status of someone who came to an event. */
    public static final String ATTENDED = 'Attended';
    /** How far back a finished shift or event still asks for a survey. */
    public static final Integer DAYS_OPEN = 7;
    /** How far back a finished shift or event still gets an invite, so a send that keeps failing stops. */
    public static final Integer INVITE_DAYS = 3;

    /**
     * One person's completed shifts that ended in a window.
     * @param contactId the person
     * @param fromTime the earliest end
     * @param toTime the latest end
     * @return the assignments, newest first
     */
    public static List<PW_Assignment__c> completedAssignments(Id contactId, Datetime fromTime, Datetime toTime) {
        return [
            SELECT Id, PW_Shift__c, PW_Shift__r.Name, PW_Shift__r.PW_End__c
            FROM PW_Assignment__c
            WHERE
                PW_Contact__c = :contactId
                AND PW_Status__c = :COMPLETED
                AND PW_Shift__r.PW_End__c >= :fromTime
                AND PW_Shift__r.PW_End__c <= :toTime
            WITH SYSTEM_MODE
            ORDER BY PW_Shift__r.PW_End__c DESC
            LIMIT 200
        ];
    }

    /**
     * One person's attended events that ended in a window.
     * @param contactId the person
     * @param fromTime the earliest end
     * @param toTime the latest end
     * @return the registrations, newest first
     */
    public static List<PW_Registration__c> attendedRegistrations(Id contactId, Datetime fromTime, Datetime toTime) {
        return [
            SELECT Id, PW_Event__c, PW_Event__r.Name, PW_Event__r.PW_End__c
            FROM PW_Registration__c
            WHERE
                PW_Registrant__c = :contactId
                AND PW_Status__c = :ATTENDED
                AND PW_Event__r.PW_End__c >= :fromTime
                AND PW_Event__r.PW_End__c <= :toTime
            WITH SYSTEM_MODE
            ORDER BY PW_Event__r.PW_End__c DESC
            LIMIT 200
        ];
    }

    /**
     * The shifts and events a person already rated.
     * @param contactId the person
     * @return the Shift and Event Ids
     */
    public static Set<Id> answeredSubjects(Id contactId) {
        Set<Id> subjects = new Set<Id>();
        for (PW_Survey_Response__c response : [
            SELECT PW_Booking__r.PW_Shift__c, PW_Registration__r.PW_Event__c
            FROM PW_Survey_Response__c
            WHERE PW_Contact__c = :contactId
            WITH SYSTEM_MODE
            ORDER BY PW_Submitted_On__c DESC
            LIMIT 1000
        ]) {
            subjects.add(response.PW_Booking__r?.PW_Shift__c);
            subjects.add(response.PW_Registration__r?.PW_Event__c);
        }
        subjects.remove(null);
        return subjects;
    }

    /**
     * A person's completed assignment on a shift, with what a survey answer records.
     * @param contactId the person
     * @param shiftId the shift
     * @return the assignment, or null when the person did not serve it
     */
    public static PW_Assignment__c servedShift(Id contactId, Id shiftId) {
        List<PW_Assignment__c> rows = [
            SELECT Id, PW_Shift__r.PW_Role__r.PW_Program__c, PW_Shift__r.PW_Event__c, PW_Shift__r.PW_Lead_Contact__c
            FROM PW_Assignment__c
            WHERE PW_Contact__c = :contactId AND PW_Shift__c = :shiftId AND PW_Status__c = :COMPLETED
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        return rows.isEmpty() ? null : rows[0];
    }

    /**
     * A person's attended registration for an event, with what a survey answer records.
     * @param contactId the person
     * @param eventId the event
     * @return the registration, or null when the person did not come
     */
    public static PW_Registration__c attendedEvent(Id contactId, Id eventId) {
        List<PW_Registration__c> rows = [
            SELECT Id, PW_Event__c, PW_Event__r.PW_Program__c
            FROM PW_Registration__c
            WHERE PW_Registrant__c = :contactId AND PW_Event__c = :eventId AND PW_Status__c = :ATTENDED
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        return rows.isEmpty() ? null : rows[0];
    }

    /**
     * Whether a person already rated an assignment or registration.
     * @param contactId the person
     * @param recordId the assignment or registration
     * @return true when they did
     */
    public static Boolean answered(Id contactId, Id recordId) {
        return [
                SELECT COUNT()
                FROM PW_Survey_Response__c
                WHERE PW_Contact__c = :contactId AND (PW_Booking__c = :recordId OR PW_Registration__c = :recordId)
                WITH SYSTEM_MODE
            ] > 0;
    }

    /**
     * Saves survey answers.
     * @param responses the answers
     */
    public static void insertResponses(List<PW_Survey_Response__c> responses) {
        Database.insert(responses, AccessLevel.SYSTEM_MODE);
    }

    /**
     * Completed assignments on shifts that ended in the last INVITE_DAYS days and were not invited yet.
     * @param asOf the time the invites go out
     * @param maxRows the most to return
     * @return the assignments, oldest shift first
     */
    public static List<PW_Assignment__c> dueAssignments(Datetime asOf, Integer maxRows) {
        Datetime since = asOf.addDays(-INVITE_DAYS);
        return [
            SELECT Id, PW_Contact__c, PW_Shift__c, PW_Shift__r.Name, PW_Shift__r.PW_End__c
            FROM PW_Assignment__c
            WHERE
                PW_Status__c = :COMPLETED
                AND PW_Survey_Sent_On__c = NULL
                AND PW_Contact__c != NULL
                AND PW_Shift__r.PW_End__c > :since
                AND PW_Shift__r.PW_End__c <= :asOf
            WITH SYSTEM_MODE
            ORDER BY PW_Shift__r.PW_End__c
            LIMIT :maxRows
        ];
    }

    /**
     * Attended registrations for events that ended in the last INVITE_DAYS days and were not invited yet.
     * @param asOf the time the invites go out
     * @param maxRows the most to return
     * @return the registrations, oldest event first
     */
    public static List<PW_Registration__c> dueRegistrations(Datetime asOf, Integer maxRows) {
        Datetime since = asOf.addDays(-INVITE_DAYS);
        return [
            SELECT Id, PW_Registrant__c, PW_Event__c, PW_Event__r.Name, PW_Event__r.PW_End__c
            FROM PW_Registration__c
            WHERE
                PW_Status__c = :ATTENDED
                AND PW_Survey_Sent_On__c = NULL
                AND PW_Registrant__c != NULL
                AND PW_Event__r.PW_End__c > :since
                AND PW_Event__r.PW_End__c <= :asOf
            WITH SYSTEM_MODE
            ORDER BY PW_Event__r.PW_End__c
            LIMIT :maxRows
        ];
    }

    /**
     * Stamps Survey Sent On in one update, so nobody is invited twice.
     * @param records the assignments and registrations, with Survey Sent On set
     */
    public static void stampSent(List<SObject> records) {
        Database.update(records, AccessLevel.SYSTEM_MODE);
    }
}
