/**
 * Reads for coverage requests, in user mode with bind variables. PW_SwapsCoverageSystem runs the
 * same reads in system mode for a shift lead's request from the portal, and saves every request.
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
        'AND PW_Status__c != :cancelled) AND Id != :leadId ORDER BY PW_Last_Shift_Date__c DESC NULLS LAST, Id LIMIT ' +
        MAX_POOL;
    private static final String SHIFT_FIELDS =
        'Id, Name, PW_Start__c, PW_Status__c, PW_Open_Spots__c, PW_Lead_Contact__c, PW_Location__r.Name, ' +
        'PW_Role__r.PW_Location__r.Name';
    private static final String DUE_SOQL =
        'SELECT Id, CreatedDate, PW_Status__c, PW_Spots_Needed__c, PW_Waves_Sent__c, PW_Last_Wave_At__c, ' +
        'PW_Shift__c, PW_Shift__r.Name, PW_Shift__r.PW_Start__c, PW_Shift__r.PW_Status__c, ' +
        'PW_Shift__r.PW_Open_Spots__c, PW_Shift__r.PW_Lead_Contact__c, PW_Shift__r.PW_Location__r.Name, ' +
        'PW_Shift__r.PW_Role__r.PW_Location__r.Name FROM PW_Coverage_Request__c WHERE PW_Status__c = :open ' +
        'AND (PW_Last_Wave_At__c = NULL OR PW_Last_Wave_At__c <= :cutoff) ';
    /**
     * Which shifts auto-fill may offer, for this selector and PW_AutoFillJob.start (A37, A38): open
     * with spots left (or no limit), starting inside the window, and shown on the portal to a
     * signed-in volunteer. Binds come from openShiftBinds.
     */
    public static final String OPEN_SHIFTS_WHERE =
        'WHERE PW_Status__c = :open AND (PW_Open_Spots__c > 0 OR PW_Open_Spots__c = NULL) ' +
        'AND PW_Start__c > :startsAfter AND PW_Start__c <= :startsBy ' +
        // Only what the portal shows a signed-in volunteer (SWP-007, as SHF-007 resolves it): program
        // and role Active with Show on Portal, and Who Can See It Public or Volunteers Only after Same as
        // Role follows the role and Same as Program follows the program.
        'AND PW_Role__r.PW_Status__c = :active AND PW_Role__r.PW_Show_On_Portal__c = TRUE ' +
        'AND PW_Role__r.PW_Program__r.PW_Status__c = :active AND PW_Role__r.PW_Program__r.PW_Show_On_Portal__c = TRUE ' +
        'AND (PW_Visibility__c IN :shown OR (PW_Visibility__c = :sameAsRole AND (PW_Role__r.PW_Visibility__c IN :shown ' +
        'OR (PW_Role__r.PW_Visibility__c = :sameAsProgram AND PW_Role__r.PW_Program__r.PW_Visibility__c IN :shown)))) ';
    private static final String OPEN_SHIFTS_SOQL = 'SELECT ' + SHIFT_FIELDS + ' FROM PW_Shift__c ' + OPEN_SHIFTS_WHERE;
    private static final String SHIFT_BOOKINGS_SOQL =
        'SELECT PW_Shift__c, PW_Contact__c, CreatedDate FROM PW_Assignment__c WHERE PW_Shift__c IN :shiftIds ' +
        'AND PW_Contact__c != NULL AND PW_Status__c != :cancelled ORDER BY CreatedDate DESC, Id LIMIT 10000';
    private static final String ASKED_SOQL =
        'SELECT PW_Contact__c, PW_Related_Record_Id__c FROM PW_Message__c WHERE PW_Related_Record_Id__c IN :relatedIds ' +
        'AND PW_Template_Name__c = :templateKey AND PW_Contact__c != NULL LIMIT 20000';
    private static final String ACTIVE_POOL_SOQL =
        'SELECT Id FROM Contact WHERE PW_Volunteer_Status__c = :active ' +
        'ORDER BY PW_Last_Shift_Date__c DESC NULLS LAST, Id LIMIT :maxRows';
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
     * Active volunteers who are not on the shift and do not lead it, most recently active first.
     * @param shift the shift, with its Lead Volunteer
     * @return at most MAX_POOL Contact Ids
     */
    public virtual List<Id> selectPool(PW_Shift__c shift) {
        Map<String, Object> binds = new Map<String, Object>{
            'active' => 'Active',
            'shiftId' => shift.Id,
            'cancelled' => 'Cancelled',
            'leadId' => shift.PW_Lead_Contact__c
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
     * Open coverage requests whose wait has passed, with their shifts, soonest shift first (A31).
     * @param cutoff a request whose last wave went out after this still waits
     * @param onlyIds limit to these requests, or null for any
     * @param maxRows the most to answer
     * @return the due requests
     */
    public virtual List<PW_Coverage_Request__c> selectDueRequests(Datetime cutoff, Set<Id> onlyIds, Integer maxRows) {
        Map<String, Object> binds = new Map<String, Object>{
            'open' => 'Open',
            'cutoff' => cutoff,
            'onlyIds' => onlyIds,
            'maxRows' => maxRows
        };
        String soql = DUE_SOQL + (onlyIds == null ? '' : 'AND Id IN :onlyIds ');
        return Database.queryWithBinds(soql + 'ORDER BY PW_Shift__r.PW_Start__c, Id LIMIT :maxRows', binds, mode());
    }

    /**
     * Open shifts with spots left (or no limit) that start inside a window, soonest first (A31), and
     * that the portal shows a signed-in volunteer (A37).
     * @param window the window's start, then its end
     * @param onlyIds limit to these shifts, or null for any
     * @param maxRows the most to answer
     * @return the shifts
     */
    public virtual List<PW_Shift__c> selectOpenShifts(List<Datetime> window, Set<Id> onlyIds, Integer maxRows) {
        Map<String, Object> binds = openShiftBinds(window);
        binds.put('onlyIds', onlyIds);
        binds.put('maxRows', maxRows);
        String soql = OPEN_SHIFTS_SOQL + (onlyIds == null ? '' : 'AND Id IN :onlyIds ');
        return Database.queryWithBinds(soql + 'ORDER BY PW_Start__c, Id LIMIT :maxRows', binds, mode());
    }

    /**
     * The binds OPEN_SHIFTS_WHERE needs.
     * @param window the window's start, then its end
     * @return the binds
     */
    public static Map<String, Object> openShiftBinds(List<Datetime> window) {
        return new Map<String, Object>{
            'open' => 'Open',
            'active' => 'Active',
            'shown' => new List<String>{ 'Public', 'Volunteers Only' },
            'sameAsRole' => 'Same as Role',
            'sameAsProgram' => 'Same as Program',
            'startsAfter' => window[0],
            'startsBy' => window[1]
        };
    }

    /**
     * Everyone on the shifts who has not cancelled, newest booking first.
     * @param shiftIds the shifts
     * @return the bookings
     */
    public virtual List<PW_Assignment__c> selectShiftBookings(Set<Id> shiftIds) {
        Map<String, Object> binds = new Map<String, Object>{ 'shiftIds' => shiftIds, 'cancelled' => 'Cancelled' };
        return Database.queryWithBinds(SHIFT_BOOKINGS_SOQL, binds, mode());
    }

    /**
     * Who already got an email from a template about each record (a coverage request or a shift).
     * @param relatedIds the records, as 18-character Ids
     * @param templateKey the template
     * @return the logged Messages
     */
    public virtual List<PW_Message__c> selectAsked(Set<String> relatedIds, String templateKey) {
        Map<String, Object> binds = new Map<String, Object>{ 'relatedIds' => relatedIds, 'templateKey' => templateKey };
        return Database.queryWithBinds(ASKED_SOQL, binds, mode());
    }

    /**
     * Active volunteers, most recently active first, for a batch of waves or offers.
     * @param maxRows the most to answer, at most 400
     * @return their Contact Ids
     */
    public virtual List<Id> selectActivePool(Integer maxRows) {
        Map<String, Object> binds = new Map<String, Object>{ 'active' => 'Active', 'maxRows' => maxRows };
        return new List<Id>(
            new Map<Id, Contact>((List<Contact>) Database.queryWithBinds(ACTIVE_POOL_SOQL, binds, mode())).keySet()
        );
    }
}
