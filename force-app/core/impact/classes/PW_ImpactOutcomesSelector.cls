/**
 * Staff reads for the Outcomes part of the Impact service: Impact Metrics, their entry totals, and
 * the Program behind a Shift or an Event. Every query runs in user mode with bind variables.
 */
public inherited sharing class PW_ImpactOutcomesSelector extends PW_Selector {
    private static final Integer MAX_METRICS = 2000;

    /**
     * The Impact Metric object.
     * @return PW_Impact_Metric__c
     */
    protected override Schema.SObjectType getSObjectType() {
        return PW_Impact_Metric__c.SObjectType;
    }

    /**
     * The metric fields every view needs.
     * @return the fields
     */
    protected override List<Schema.SObjectField> getFields() {
        return new List<Schema.SObjectField>{
            PW_Impact_Metric__c.Name,
            PW_Impact_Metric__c.PW_Unit__c,
            PW_Impact_Metric__c.PW_Program__c,
            PW_Impact_Metric__c.PW_Description__c,
            PW_Impact_Metric__c.PW_Show_On_Portal__c,
            PW_Impact_Metric__c.PW_Active__c
        };
    }

    /**
     * Metrics in name order.
     * @return the order
     */
    protected override String getOrderBy() {
        return 'Name ASC, Id ASC';
    }

    /**
     * Metrics by Id, with their Program's name.
     * @param metricIds the metrics
     * @return the metrics the running user can see
     */
    public List<PW_Impact_Metric__c> selectWithProgram(Set<Id> metricIds) {
        return [
            SELECT
                Id,
                Name,
                PW_Unit__c,
                PW_Program__c,
                PW_Program__r.Name,
                PW_Description__c,
                PW_Show_On_Portal__c,
                PW_Active__c
            FROM PW_Impact_Metric__c
            WHERE Id IN :metricIds
            WITH USER_MODE
            ORDER BY Name ASC, Id ASC
        ];
    }

    /**
     * Every metric the running user can see, active or retired, with its Program's name.
     * @return the metrics in name order
     */
    public List<PW_Impact_Metric__c> selectAllWithProgram() {
        return [
            SELECT
                Id,
                Name,
                PW_Unit__c,
                PW_Program__c,
                PW_Program__r.Name,
                PW_Description__c,
                PW_Show_On_Portal__c,
                PW_Active__c
            FROM PW_Impact_Metric__c
            WITH USER_MODE
            ORDER BY Name ASC, Id ASC
            LIMIT :MAX_METRICS
        ];
    }

    /**
     * Entry counts and amounts per metric and calendar month, so a caller can total any year
     * without a second query.
     * @param metricIds the metrics
     * @return rows with metricId, yr, mo, entries, and amount
     */
    public List<AggregateResult> selectMonthlyTotals(Set<Id> metricIds) {
        return [
            SELECT
                PW_Impact_Metric__c metricId,
                CALENDAR_YEAR(PW_Date__c) yr,
                CALENDAR_MONTH(PW_Date__c) mo,
                COUNT(Id) entries,
                SUM(PW_Amount__c) amount
            FROM PW_Impact_Entry__c
            WHERE PW_Impact_Metric__c IN :metricIds
            WITH USER_MODE
            GROUP BY PW_Impact_Metric__c, CALENDAR_YEAR(PW_Date__c), CALENDAR_MONTH(PW_Date__c)
        ];
    }

    /**
     * Programs by Id, to check the running user can see them.
     * @param programIds the programs
     * @return the programs the running user can see
     */
    public List<PW_Program__c> selectPrograms(Set<Id> programIds) {
        return [SELECT Id, Name FROM PW_Program__c WHERE Id IN :programIds WITH USER_MODE];
    }

    /**
     * Shifts by Id, with the Program of their Role and of their Event.
     * @param shiftIds the shifts
     * @return the shifts the running user can see
     */
    public List<PW_Shift__c> selectShiftPrograms(Set<Id> shiftIds) {
        return [
            SELECT Id, PW_Event__c, PW_Role__r.PW_Program__c, PW_Event__r.PW_Program__c
            FROM PW_Shift__c
            WHERE Id IN :shiftIds
            WITH USER_MODE
        ];
    }

    /**
     * Events by Id, with their Program.
     * @param eventIds the events
     * @return the events the running user can see
     */
    public List<PW_Event__c> selectEventPrograms(Set<Id> eventIds) {
        return [SELECT Id, PW_Program__c FROM PW_Event__c WHERE Id IN :eventIds WITH USER_MODE];
    }
}
