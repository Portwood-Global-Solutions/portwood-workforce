/**
 * Reads and saves for coverage requests, in user mode with bind variables. PW_SwapsCoverageSystem
 * runs the same work in system mode for a shift lead's request from the portal.
 */
public inherited sharing virtual class PW_SwapsCoverageSelector {
    /** The most people one wave looks at: Matching.scoreForShift takes 200 at a time. */
    public static final Integer MAX_POOL = 200;
    private static final String SHIFT_SOQL =
        'SELECT Id, Name, PW_Start__c, PW_Open_Spots__c, PW_Lead_Contact__c, PW_Location__r.Name, ' +
        'PW_Role__r.PW_Location__r.Name FROM PW_Shift__c WHERE Id = :shiftId LIMIT 1';
    private static final String POOL_SOQL =
        'SELECT Id FROM Contact WHERE PW_Volunteer_Status__c = :active AND Id NOT IN ' +
        '(SELECT PW_Contact__c FROM PW_Assignment__c WHERE PW_Shift__c = :shiftId AND PW_Contact__c != NULL ' +
        'AND PW_Status__c != :cancelled) ORDER BY PW_Last_Shift_Date__c DESC NULLS LAST, Id LIMIT ' +
        MAX_POOL;
    private static final String COVERAGE_SOQL =
        'SELECT Id, PW_Shift__c, PW_Shift__r.Name, PW_Shift__r.PW_Start__c, PW_Shift__r.PW_Open_Spots__c, ' +
        'PW_Spots_Needed__c, PW_Waves_Sent__c, PW_Status__c FROM PW_Coverage_Request__c WHERE PW_Status__c IN :statuses ';

    /**
     * How the work runs: user mode here.
     * @return the access level for every read and save
     */
    protected virtual AccessLevel mode() {
        return AccessLevel.USER_MODE;
    }

    /**
     * A shift with what a cover email needs.
     * @param shiftId the shift
     * @return the shift, or null when it does not exist or cannot be seen
     */
    public virtual PW_Shift__c selectShift(Id shiftId) {
        List<PW_Shift__c> rows = Database.queryWithBinds(
            SHIFT_SOQL,
            new Map<String, Object>{ 'shiftId' => shiftId },
            mode()
        );
        return rows.isEmpty() ? null : rows[0];
    }

    /**
     * Active volunteers who are not on the shift, most recently active first.
     * @param shiftId the shift
     * @return at most MAX_POOL Contact Ids
     */
    public virtual List<Id> selectPool(Id shiftId) {
        Map<String, Object> binds = new Map<String, Object>{
            'active' => 'Active',
            'shiftId' => shiftId,
            'cancelled' => 'Cancelled'
        };
        return new List<Id>(
            new Map<Id, Contact>((List<Contact>) Database.queryWithBinds(POOL_SOQL, binds, mode())).keySet()
        );
    }

    /**
     * Coverage requests by status, optionally for shifts that start inside a window.
     * @param statuses the statuses to show
     * @param startsFrom the earliest shift start, or null
     * @param startsBefore the shift start to stop before, or null
     * @return at most 200 requests, soonest shift first
     */
    public List<PW_Coverage_Request__c> selectCoverage(
        List<String> statuses,
        Datetime startsFrom,
        Datetime startsBefore
    ) {
        String soql = COVERAGE_SOQL;
        Map<String, Object> binds = new Map<String, Object>{ 'statuses' => statuses };
        if (startsFrom != null) {
            soql += 'AND PW_Shift__r.PW_Start__c >= :startsFrom AND PW_Shift__r.PW_Start__c < :startsBefore ';
            binds.put('startsFrom', startsFrom);
            binds.put('startsBefore', startsBefore);
        }
        return Database.queryWithBinds(soql + 'ORDER BY PW_Shift__r.PW_Start__c, Id LIMIT 200', binds, mode());
    }

    /**
     * Saves a new coverage request.
     * @param request the request
     */
    public virtual void insertRequest(PW_Coverage_Request__c request) {
        Database.insert(request, true, AccessLevel.USER_MODE);
    }
}
