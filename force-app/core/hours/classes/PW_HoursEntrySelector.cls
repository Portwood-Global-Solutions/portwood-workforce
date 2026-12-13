/**
 * Every query of the staff side of the Entry part of the Hours service. Runs in user mode, so a
 * staff member sees only the people, programs, and placements they may see.
 */
public with sharing class PW_HoursEntrySelector {
    private static final Integer MAX_ROWS = 2000;

    /**
     * Reads people with the hours already on their record near some days, so the daily limit can be
     * checked; PW_HoursRules says which hours count.
     * @param contactIds the people
     * @param fromDay the first day
     * @param toDay the last day
     * @return the people with their Time Entries and Assignments in the window
     */
    public List<Contact> selectWithHoursNear(Set<Id> contactIds, Date fromDay, Date toDay) {
        return PW_HoursRules.withHoursNear(contactIds, PW_HoursEntryLines.range(fromDay, toDay), AccessLevel.USER_MODE);
    }

    /**
     * Reads programs by Id.
     * @param programIds the programs
     * @return the programs with their name and chapter
     */
    public Map<Id, PW_Program__c> selectPrograms(Set<Id> programIds) {
        return new Map<Id, PW_Program__c>(
            [SELECT Id, Name, PW_Chapter__c FROM PW_Program__c WHERE Id IN :programIds WITH USER_MODE LIMIT :MAX_ROWS]
        );
    }

    /**
     * Reads placements by Id, with the person and the program of the placement's role.
     * @param placementIds the placements
     * @return the placements
     */
    public Map<Id, PW_Placement__c> selectPlacements(Set<Id> placementIds) {
        return new Map<Id, PW_Placement__c>(
            [
                SELECT
                    Id,
                    PW_Contact__c,
                    PW_Chapter__c,
                    PW_Role__r.PW_Program__c,
                    PW_Role__r.PW_Program__r.Name,
                    PW_Role__r.PW_Program__r.PW_Chapter__c
                FROM PW_Placement__c
                WHERE Id IN :placementIds
                WITH USER_MODE
                LIMIT :MAX_ROWS
            ]
        );
    }

    /**
     * Reads the rolled-up totals of some people.
     * @param contactIds the people
     * @return the people with their totals, by Id
     */
    public Map<Id, Contact> selectTotals(Set<Id> contactIds) {
        return new Map<Id, Contact>(
            [
                SELECT
                    Id,
                    PW_Hours_This_Year__c,
                    PW_Lifetime_Hours__c,
                    PW_Shifts_Completed__c,
                    PW_No_Show_Count__c,
                    PW_First_Service_Date__c,
                    PW_Last_Shift_Date__c
                FROM Contact
                WHERE Id IN :contactIds
                WITH USER_MODE
                LIMIT :MAX_ROWS
            ]
        );
    }
}
