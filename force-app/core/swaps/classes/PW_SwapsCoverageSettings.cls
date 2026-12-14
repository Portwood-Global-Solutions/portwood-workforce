/**
 * The Portwood Settings that coverage waves and the nightly auto-fill follow (SWP-006), with their
 * defaults when a value is blank.
 */
public inherited sharing class PW_SwapsCoverageSettings {
    private static final Integer DEFAULT_SIZE = 10;
    private static final Integer DEFAULT_WAIT_MINUTES = 60;
    private static final Integer DEFAULT_FILL_HOURS = 72;
    private static final String SETTINGS_RECORD = 'Default';

    /** Portwood Settings, which a test may set in memory (custom metadata cannot be inserted). */
    @TestVisible
    private static PW_Settings__mdt settingsInUse;

    /**
     * How many people one wave or offer reaches: People per Coverage Round, else 10.
     * @return the wave size
     */
    public static Integer waveSize() {
        Decimal configured = settings()?.PW_Coverage_Wave_Size__c;
        return configured == null || configured < 1 ? DEFAULT_SIZE : configured.intValue();
    }

    /**
     * How long a request waits for a yes before its next wave: Minutes Between Coverage Rounds.
     * @return the minutes
     */
    public static Integer waitMinutes() {
        Decimal configured = settings()?.PW_Coverage_Wave_Minutes__c;
        return configured == null || configured < 0 ? DEFAULT_WAIT_MINUTES : configured.intValue();
    }

    /**
     * Whether Nightly Auto-Fill is on.
     * @return true when on
     */
    public static Boolean autoFillOn() {
        return settings()?.PW_Auto_Fill_Enabled__c == true;
    }

    /**
     * How far ahead the auto-fill looks: Auto-Fill Window (Hours), else 72.
     * @return the hours
     */
    public static Integer autoFillHours() {
        Decimal configured = settings()?.PW_Auto_Fill_Hours__c;
        return configured == null || configured < 1 ? DEFAULT_FILL_HOURS : configured.intValue();
    }

    /**
     * How many coverage requests or shifts one job batch takes: 50, or fewer when People per
     * Coverage Round is so large that 50 waves would pass Messaging's 200 emails a call.
     * @return the batch size
     */
    public static Integer batchSize() {
        return Math.max(1, Math.min(PW_SwapsCoverageBatch.MAX_TARGETS, PW_SwapsCoverageBatch.MAX_EMAILS / waveSize()));
    }

    /**
     * The org's time zone for dates in emails and links: Default Time Zone in Portwood Settings,
     * else the running user's.
     * @return the time zone Id
     */
    public static String timeZone() {
        String configured = settings()?.PW_Default_Time_Zone__c;
        return String.isBlank(configured) ? UserInfo.getTimeZone().getID() : configured;
    }

    private static PW_Settings__mdt settings() {
        return settingsInUse ?? PW_Settings__mdt.getInstance(SETTINGS_RECORD);
    }

    /**
     * Logs a warning when a job's batches failed, since a failed batch is otherwise silent.
     * @param source the job class name
     * @param jobId the batch job
     */
    public static void logFailedBatches(String source, Id jobId) {
        for (AsyncApexJob run : [
            SELECT NumberOfErrors, TotalJobItems
            FROM AsyncApexJob
            WHERE Id = :jobId
            WITH SYSTEM_MODE
            LIMIT 1
        ]) {
            warnIfFailed(source, run.NumberOfErrors, run.TotalJobItems);
        }
    }

    /**
     * Logs a warning when any batch of a job failed.
     * @param source the job class name
     * @param failed how many batches failed
     * @param total how many batches ran
     * @return true when a warning was logged
     */
    @TestVisible
    private static Boolean warnIfFailed(String source, Integer failed, Integer total) {
        if (failed == null || failed < 1) {
            return false;
        }
        PW_ErrorLog.log(source, failed + ' of ' + total + ' batches failed', PW_ErrorLog.SEVERITY_WARNING);
        return true;
    }
}
