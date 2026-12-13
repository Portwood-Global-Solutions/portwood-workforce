/**
 * Every query the Patterns part of the ShiftGeneration service runs: the role a schedule is for,
 * locations and their time zones, events, closed dates, and shift patterns. Every query runs in
 * user mode with bind variables, so object, field, and sharing access are enforced for the running
 * user.
 */
public inherited sharing class PW_ShiftGenerationPatternsSelector {
    /**
     * Reads one role with its program and its location's time zone.
     * @param roleId the role
     * @return the role, or null when the running user cannot see it
     */
    public PW_Role__c selectRole(Id roleId) {
        List<PW_Role__c> roles = [
            SELECT Id, Name, PW_Program__c, PW_Location__c, PW_Location__r.PW_Time_Zone__c
            FROM PW_Role__c
            WHERE Id = :roleId
            WITH USER_MODE
            LIMIT 1
        ];
        return roles.isEmpty() ? null : roles[0];
    }

    /**
     * Reads one location's time zone.
     * @param locationId the location
     * @return the location, or null when the running user cannot see it
     */
    public PW_Location__c selectLocation(Id locationId) {
        List<PW_Location__c> locations = [
            SELECT Id, PW_Time_Zone__c
            FROM PW_Location__c
            WHERE Id = :locationId
            WITH USER_MODE
            LIMIT 1
        ];
        return locations.isEmpty() ? null : locations[0];
    }

    /**
     * Reads which of some events the running user can see.
     * @param eventIds the event Ids
     * @return the Ids of the events found
     */
    public Set<Id> selectEventIds(Set<Id> eventIds) {
        return new Map<Id, PW_Event__c>([SELECT Id FROM PW_Event__c WHERE Id IN :eventIds WITH USER_MODE]).keySet();
    }

    /**
     * Reads the closed dates in a date range that close everything, or one of some locations or
     * programs. A closed date with no location and no program closes everything; one with a
     * location closes that location; one with a program closes that program.
     * @param fromDate the first day
     * @param throughDate the last day
     * @param scopeIds the locations the shifts are at and the programs they belong to
     * @return the closed dates, by date
     */
    public List<PW_Closed_Date__c> selectClosedDates(Date fromDate, Date throughDate, Set<Id> scopeIds) {
        return [
            SELECT Id, Name, PW_Date__c, PW_Location__c, PW_Program__c, PW_Reason__c
            FROM PW_Closed_Date__c
            WHERE
                PW_Date__c >= :fromDate
                AND PW_Date__c <= :throughDate
                AND (PW_Location__c = NULL
                OR PW_Location__c IN :scopeIds)
                AND (PW_Program__c = NULL
                OR PW_Program__c IN :scopeIds)
            WITH USER_MODE
            ORDER BY PW_Date__c ASC
        ];
    }

    /**
     * Reads the active ones of some shift patterns, as selectPatterns does.
     * @param patternIds the patterns
     * @return the active patterns the running user can see
     */
    public List<PW_Shift_Pattern__c> selectActivePatterns(Set<Id> patternIds) {
        List<PW_Shift_Pattern__c> active = new List<PW_Shift_Pattern__c>();
        for (PW_Shift_Pattern__c pattern : selectPatterns(patternIds)) {
            if (pattern.PW_Active__c) {
                active.add(pattern);
            }
        }
        return active;
    }

    /**
     * Reads shift patterns with what generating their shifts needs: the role, its program, and the
     * time zones of the pattern's and the role's locations.
     * @param patternIds the patterns
     * @return the patterns the running user can see
     */
    public List<PW_Shift_Pattern__c> selectPatterns(Set<Id> patternIds) {
        return [
            SELECT
                Id,
                Name,
                PW_Role__c,
                PW_Role__r.Name,
                PW_Role__r.PW_Program__c,
                PW_Role__r.PW_Location__c,
                PW_Role__r.PW_Location__r.PW_Time_Zone__c,
                PW_Recurrence_Rule__c,
                PW_Start_Time__c,
                PW_Duration_Minutes__c,
                PW_Capacity__c,
                PW_Open_Ended__c,
                PW_Starts_On__c,
                PW_Ends_On__c,
                PW_Generate_Weeks_Ahead__c,
                PW_Skip_Dates__c,
                PW_Location__c,
                PW_Location__r.PW_Time_Zone__c,
                PW_Event__c,
                PW_Visibility__c,
                PW_Generated_Through__c,
                PW_Active__c
            FROM PW_Shift_Pattern__c
            WHERE Id IN :patternIds
            WITH USER_MODE
            ORDER BY Id ASC
        ];
    }
}
