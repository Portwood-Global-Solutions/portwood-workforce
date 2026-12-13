/**
 * Counts for the Console Home to-do list, in user mode, so each person counts only the records
 * they can see. Every value goes in a bind.
 */
public inherited sharing class PW_InsightsHomeSelector {
    /**
     * Counts shifts that start in a window, are not cancelled, and still have open spots.
     * @param startsFrom the earliest start
     * @param startsBefore the start to stay before
     * @return the count
     */
    public Integer countShiftsShort(Datetime startsFrom, Datetime startsBefore) {
        return [
            SELECT COUNT()
            FROM PW_Shift__c
            WHERE
                PW_Start__c >= :startsFrom
                AND PW_Start__c < :startsBefore
                AND PW_Status__c = 'Open'
                AND PW_Open_Spots__c > 0
            WITH USER_MODE
        ];
    }

    /**
     * Counts valid waiver signatures that expire in a window.
     * @param fromDay the first day
     * @param toDay the last day
     * @return the count
     */
    public Integer countWaiversExpiring(Date fromDay, Date toDay) {
        return [
            SELECT COUNT()
            FROM PW_Waiver_Acceptance__c
            WHERE PW_Status__c = 'Valid' AND PW_Expires_On__c >= :fromDay AND PW_Expires_On__c <= :toDay
            WITH USER_MODE
        ];
    }

    /**
     * Counts incidents that are not closed.
     * @return the count
     */
    public Integer countIncidentsOpen() {
        return [SELECT COUNT() FROM PW_Incident__c WHERE PW_Status__c != 'Closed' WITH USER_MODE];
    }
}
