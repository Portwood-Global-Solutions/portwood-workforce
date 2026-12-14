/**
 * Saves the Portwood events no person may publish to the outbox (A39, RT-21). A row with Kind
 * Application Submitted is published as PW_Application_Submitted__e by
 * `ProviderSlots.publishOutboxEvents`, from the outbox's change-event trigger, as the Automated
 * Process user. This is the one helper that saves such rows.
 *
 * Why system mode and without sharing: no permission set may create an Outgoing Provider Request,
 * and the Apply page calls this as the site guest, who holds no object access at all. It saves only
 * the Kind, the Record ID, and the details it is given, never an adapter, a Correlation ID, or a
 * signature, so a row it saves can never be sent to a provider.
 */
public without sharing class PW_OutboxEvents {
    /** The Kind of a row that publishes PW_Application_Submitted__e. */
    public static final String APPLICATION_SUBMITTED = 'Application Submitted';
    /** The details key for the person who applied (the event's Person ID). */
    public static final String PERSON_ID = 'personId';
    /** The details key for the Intake Form applied on (the event's Form ID). */
    public static final String FORM_ID = 'formId';
    private static final Set<String> EVENT_KINDS = new Set<String>{ APPLICATION_SUBMITTED };
    private static final Integer MAX_DETAILS = 32768;

    /**
     * Saves one event row.
     * @param kind the event's Kind; only Application Submitted
     * @param recordId the record the event is about, such as the Application
     * @param details the event's other values, such as PERSON_ID and FORM_ID; may be null
     * @return the saved row's Id
     */
    public static Id queue(String kind, Id recordId, Map<String, Object> details) {
        return queueAll(kind, new Map<Id, Map<String, Object>>{ recordId => details })[0].Id;
    }

    /**
     * Saves one event row per record, with one DML statement.
     * @param kind the events' Kind; only Application Submitted
     * @param detailsByRecordId the details of each event, by the record it is about
     * @return the saved rows
     */
    public static List<PW_Provider_Outbox__c> queueAll(String kind, Map<Id, Map<String, Object>> detailsByRecordId) {
        Map<Id, Map<String, Object>> given = detailsByRecordId ?? new Map<Id, Map<String, Object>>();
        require(EVENT_KINDS.contains(kind) && !given.containsKey(null), 'An event row needs its Kind and record');
        List<PW_Provider_Outbox__c> rows = new List<PW_Provider_Outbox__c>();
        for (Id recordId : given.keySet()) {
            String details = JSON.serialize(given.get(recordId) ?? new Map<String, Object>());
            require(details.length() <= MAX_DETAILS, 'Event details are too long');
            rows.add(
                new PW_Provider_Outbox__c(PW_Kind__c = kind, PW_Record_Id__c = recordId, PW_Payload_Json__c = details)
            );
        }
        if (!rows.isEmpty()) {
            Database.insert(rows, AccessLevel.SYSTEM_MODE);
        }
        return rows;
    }

    private static void require(Boolean condition, String detail) {
        if (!condition) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, detail);
        }
    }
}
