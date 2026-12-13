/**
 * Logs unexpected errors by publishing `PW_Error_Log_Event__e`. The event publishes immediately,
 * so the log survives when the transaction that failed rolls back. `PW_ErrorLogEventTrigger`
 * writes each event to a `PW_Error_Log__c` record.
 *
 * Some users cannot publish the event: the portal guest user holds no object permissions, events
 * included (guest-safe endpoint standards). `PW_ErrorLogSystem.publishOrWrite` writes every
 * event the platform refuses straight to `PW_Error_Log__c` instead, so a guest's errors are kept
 * too (red team RT-05). That direct write is part of the current transaction: it is lost only if the
 * caller lets the transaction fail after logging, which guest endpoints never do (they catch,
 * log, and answer). A log that still cannot be written (no DML left, or a record the database
 * refuses) is counted in `droppedCount()`, not thrown.
 *
 * Long random values (such as sign-in links or session values) are masked before publishing so
 * a log never carries something that could sign someone in.
 */
public inherited sharing class PW_ErrorLog {
    /** Severity for an error that stopped the work. */
    public static final String SEVERITY_ERROR = 'ERROR';
    /** Severity for a problem the work recovered from. */
    public static final String SEVERITY_WARNING = 'WARNING';
    /** Severity for a notable event that is not a problem. */
    public static final String SEVERITY_INFO = 'INFO';

    private static final Integer SHORT_TEXT_LENGTH = 255;
    private static final Integer LONG_TEXT_LENGTH = 32768;
    private static final String MASK = '[masked]';
    // A run of 32+ URL-safe characters that holds a digit, or any run longer than an Apex name.
    private static final Pattern LONG_RANDOM_VALUE = Pattern.compile(
        '(?<![A-Za-z0-9_\\-])(?:(?=[A-Za-z_\\-]*[0-9])[A-Za-z0-9_\\-]{32,}|[A-Za-z0-9_\\-]{41,})'
    );

    private static Integer dropped = 0;

    /**
     * Counts log entries that could be neither published nor written in this transaction.
     * @return the number of entries lost
     */
    public static Integer droppedCount() {
        return dropped;
    }

    /**
     * Logs an exception as an error.
     * @param source class and method, or component, that caught the error
     * @param error the exception
     */
    public static void log(String source, Exception error) {
        log(source, error, null);
    }

    /**
     * Logs an exception as an error, tied to a record or request.
     * @param source class and method, or component, that caught the error
     * @param error the exception
     * @param contextId record Id or request Id the error relates to
     */
    public static void log(String source, Exception error, String contextId) {
        Entry entry = new Entry(source, error == null ? null : error.getMessage(), SEVERITY_ERROR);
        entry.stack = error == null ? null : error.getTypeName() + '\n' + error.getStackTraceString();
        entry.contextId = contextId;
        log(new List<Entry>{ entry });
    }

    /**
     * Logs a message with a severity. Use an Entry to add a context Id.
     * @param source class and method, or component, that logs the message
     * @param message what happened
     * @param severity one of the SEVERITY constants
     */
    public static void log(String source, String message, String severity) {
        log(new List<Entry>{ new Entry(source, message, severity) });
    }

    /**
     * Logs many entries with one publish call. Entries the platform refuses to publish are written
     * directly instead.
     * @param entries the entries to log; null and empty lists are ignored
     */
    public static void log(List<Entry> entries) {
        if (entries == null || entries.isEmpty()) {
            return;
        }
        List<PW_Error_Log_Event__e> events = new List<PW_Error_Log_Event__e>();
        for (Entry entry : entries) {
            events.add(toEvent(entry));
        }
        dropped += PW_ErrorLogSystem.publishOrWrite(events);
    }

    /**
     * Masks long random values and cuts text to a maximum length.
     * @param value text to clean
     * @param maxLength the longest text to keep
     * @return the cleaned text, or null for blank input
     */
    @TestVisible
    private static String clean(String value, Integer maxLength) {
        if (String.isBlank(value)) {
            return null;
        }
        String masked = LONG_RANDOM_VALUE.matcher(value).replaceAll(MASK);
        return masked.abbreviate(maxLength);
    }

    private static PW_Error_Log_Event__e toEvent(Entry entry) {
        String severity = entry.severity;
        if (severity != SEVERITY_WARNING && severity != SEVERITY_INFO) {
            severity = SEVERITY_ERROR;
        }
        return new PW_Error_Log_Event__e(
            PW_Source__c = clean(entry.source, SHORT_TEXT_LENGTH),
            PW_Message__c = clean(entry.message, LONG_TEXT_LENGTH),
            PW_Stack__c = clean(entry.stack, LONG_TEXT_LENGTH),
            PW_Context_Id__c = clean(entry.contextId, SHORT_TEXT_LENGTH),
            PW_Severity__c = severity
        );
    }

    /**
     * One log entry.
     */
    public inherited sharing class Entry {
        /** Class and method, or component, that logs the entry. */
        public String source { get; set; }
        /** What happened. */
        public String message { get; set; }
        /** Stack trace, when there is one. */
        public String stack { get; set; }
        /** Record Id or request Id the entry relates to. */
        public String contextId { get; set; }
        /** One of the SEVERITY constants; anything else is logged as ERROR. */
        public String severity { get; set; }

        /**
         * Builds an entry.
         * @param source class and method, or component, that logs the entry
         * @param message what happened
         * @param severity one of the SEVERITY constants
         */
        public Entry(String source, String message, String severity) {
            this.source = source;
            this.message = message;
            this.severity = severity;
        }

        /**
         * Sets the record Id or request Id the entry relates to.
         * @param contextId the Id
         * @return this entry
         */
        public Entry withContext(String contextId) {
            this.contextId = contextId;
            return this;
        }
    }
}
