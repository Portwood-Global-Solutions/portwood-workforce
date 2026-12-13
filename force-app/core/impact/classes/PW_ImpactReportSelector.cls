/**
 * Reads for the funder impact report: approved hours and impact entries for a period, filtered by
 * program and chapter. Every query runs in user mode with bind variables; the WHERE clause is built
 * only from the fixed pieces below, never from caller text.
 */
public inherited sharing class PW_ImpactReportSelector {
    /** The most Time Entries one hours export reads. */
    public static final Integer MAX_ROWS = 40000;
    private static final String APPROVED = 'Approved';

    private final Date startDate;
    private final Date endDate;
    private final Set<Id> programIds;
    private final Id chapterId;

    /**
     * Builds a selector for one report scope.
     * @param range the first and last day
     * @param programIds the programs, or empty for every program the user can see
     * @param chapterId the chapter, or null for every chapter
     */
    public PW_ImpactReportSelector(PW_DateRangeDto range, Set<Id> programIds, Id chapterId) {
        this.startDate = range.startDate;
        this.endDate = range.endDate;
        this.programIds = programIds;
        this.chapterId = chapterId;
    }

    /**
     * Approved hours by program and person.
     * @return rows with program, contact, and hours
     */
    public List<AggregateResult> selectHoursByProgramAndPerson() {
        return Database.queryWithBinds(
            'SELECT PW_Program__c program, PW_Contact__c contact, SUM(PW_Hours__c) hours FROM PW_Time_Entry__c' +
                hoursWhere() +
                ' GROUP BY PW_Program__c, PW_Contact__c',
            binds(),
            AccessLevel.USER_MODE
        );
    }

    /**
     * Impact entry amounts by metric and program.
     * @return rows with metric, metricName, unit, program, programName, and amount
     */
    public List<AggregateResult> selectOutcomesByMetricAndProgram() {
        return Database.queryWithBinds(
            'SELECT PW_Impact_Metric__c metric, PW_Impact_Metric__r.Name metricName, PW_Impact_Metric__r.PW_Unit__c unit,' +
                ' PW_Program__c program, PW_Program__r.Name programName, SUM(PW_Amount__c) amount' +
                ' FROM PW_Impact_Entry__c WHERE PW_Date__c >= :startDate AND PW_Date__c <= :endDate' +
                scopeWhere() +
                ' GROUP BY PW_Impact_Metric__c, PW_Impact_Metric__r.Name, PW_Impact_Metric__r.PW_Unit__c,' +
                ' PW_Program__c, PW_Program__r.Name',
            binds(),
            AccessLevel.USER_MODE
        );
    }

    /**
     * Approved Time Entries with the volunteer and program names, oldest first.
     * @return at most 40000 entries
     */
    public List<PW_Time_Entry__c> selectApprovedEntries() {
        return Database.queryWithBinds(
            'SELECT Id, PW_Date__c, PW_Hours__c, PW_Contact__r.Name, PW_Program__r.Name FROM PW_Time_Entry__c' +
                hoursWhere() +
                ' ORDER BY PW_Date__c ASC, CreatedDate ASC, Id ASC LIMIT ' +
                MAX_ROWS,
            binds(),
            AccessLevel.USER_MODE
        );
    }

    /**
     * The latest version of the logo file.
     * @param fileId a ContentDocument or ContentVersion Id
     * @return the ContentVersion Id, or null when the user cannot see it
     */
    public static Id selectLogoVersionId(Id fileId) {
        List<ContentVersion> versions = [
            SELECT Id
            FROM ContentVersion
            WHERE (ContentDocumentId = :fileId OR Id = :fileId) AND IsLatest = TRUE
            WITH USER_MODE
            LIMIT 1
        ];
        return versions.isEmpty() ? null : versions[0].Id;
    }

    private String hoursWhere() {
        return ' WHERE PW_Status__c = :approved AND PW_Date__c >= :startDate AND PW_Date__c <= :endDate' + scopeWhere();
    }

    private String scopeWhere() {
        String clause = programIds.isEmpty() ? '' : ' AND PW_Program__c IN :programIds';
        return clause + (chapterId == null ? '' : ' AND PW_Program__r.PW_Chapter__c = :chapterId');
    }

    private Map<String, Object> binds() {
        return new Map<String, Object>{
            'approved' => APPROVED,
            'startDate' => startDate,
            'endDate' => endDate,
            'programIds' => programIds,
            'chapterId' => chapterId
        };
    }
}
