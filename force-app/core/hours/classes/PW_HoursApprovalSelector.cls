/**
 * Every staff query of the Approval part of the Hours service. Runs in user mode, so staff see only
 * the hours they may see. The query text is fixed; filter values always go in bind variables.
 */
public with sharing class PW_HoursApprovalSelector {
    private static final Integer MAX_ROWS = 5000;
    private static final String SHIFT_FIELDS =
        'SELECT Id, PW_Contact__c, PW_Contact__r.Name, PW_Hours__c, PW_Hours_Status__c, PW_Shift__c, ' +
        'PW_Shift__r.Name, PW_Shift__r.PW_Start__c, PW_Shift__r.PW_End__c, PW_Shift__r.PW_Role__r.PW_Program__c, ' +
        'PW_Shift__r.PW_Role__r.PW_Program__r.Name FROM PW_Assignment__c ' +
        'WHERE PW_Hours__c != NULL AND (PW_Hours_Status__c = \'Pending\' OR PW_Hours_Status__c = NULL)';
    private static final String ENTRY_FIELDS =
        'SELECT Id, PW_Contact__c, PW_Contact__r.Name, PW_Hours__c, PW_Date__c, PW_Status__c, PW_Program__c, ' +
        'PW_Program__r.Name ' +
        'FROM PW_Time_Entry__c WHERE PW_Status__c = \'Pending\'';

    /**
     * Reads shift hours waiting for approval.
     * @param filter which hours: days, programs, and one shift, each optional
     * @return the Assignments with hours waiting, oldest first
     */
    public List<PW_Assignment__c> selectWaitingShiftHours(PW_HoursQueueFilterDto filter) {
        Map<String, Object> binds = new Map<String, Object>{ 'maxRows' => MAX_ROWS };
        String query = SHIFT_FIELDS;
        if (filter.range != null) {
            binds.put('fromAt', Datetime.newInstance(filter.range.startDate, Time.newInstance(0, 0, 0, 0)));
            binds.put('toAt', Datetime.newInstance(filter.range.endDate.addDays(1), Time.newInstance(0, 0, 0, 0)));
            query += ' AND PW_Shift__r.PW_Start__c >= :fromAt AND PW_Shift__r.PW_Start__c < :toAt';
        }
        if (filter.programIds?.isEmpty() == false) {
            binds.put('programIds', filter.programIds);
            query += ' AND PW_Shift__r.PW_Role__r.PW_Program__c IN :programIds';
        }
        if (filter.shiftId != null) {
            binds.put('shiftId', filter.shiftId);
            query += ' AND PW_Shift__c = :shiftId';
        }
        query += ' ORDER BY PW_Shift__r.PW_Start__c, Id LIMIT :maxRows';
        return Database.queryWithBinds(query, binds, AccessLevel.USER_MODE);
    }

    /**
     * Reads Time Entries waiting for approval. Time Entries are not tied to a shift, so a filter
     * on one shift finds none.
     * @param filter which hours: days and programs, each optional
     * @return the Time Entries waiting, oldest first
     */
    public List<PW_Time_Entry__c> selectWaitingTimeEntries(PW_HoursQueueFilterDto filter) {
        if (filter.shiftId != null) {
            return new List<PW_Time_Entry__c>();
        }
        Map<String, Object> binds = new Map<String, Object>{ 'maxRows' => MAX_ROWS };
        String query = ENTRY_FIELDS;
        if (filter.range != null) {
            binds.put('fromDay', filter.range.startDate);
            binds.put('toDay', filter.range.endDate);
            query += ' AND PW_Date__c >= :fromDay AND PW_Date__c <= :toDay';
        }
        if (filter.programIds?.isEmpty() == false) {
            binds.put('programIds', filter.programIds);
            query += ' AND PW_Program__c IN :programIds';
        }
        query += ' ORDER BY PW_Date__c, Id LIMIT :maxRows';
        return Database.queryWithBinds(query, binds, AccessLevel.USER_MODE);
    }

    /**
     * Reads Assignments to decide.
     * @param assignmentIds the Assignments
     * @return the Assignments with their person and hours status
     */
    public List<PW_Assignment__c> selectShiftHoursToDecide(Set<Id> assignmentIds) {
        return [
            SELECT Id, PW_Contact__c, PW_Hours__c, PW_Hours_Status__c
            FROM PW_Assignment__c
            WHERE Id IN :assignmentIds
            WITH USER_MODE
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * Reads Time Entries to decide.
     * @param entryIds the Time Entries
     * @return the Time Entries with their person and status
     */
    public List<PW_Time_Entry__c> selectTimeEntriesToDecide(Set<Id> entryIds) {
        return [
            SELECT Id, PW_Contact__c, PW_Hours__c, PW_Status__c
            FROM PW_Time_Entry__c
            WHERE Id IN :entryIds
            WITH USER_MODE
            LIMIT :MAX_ROWS
        ];
    }
}
