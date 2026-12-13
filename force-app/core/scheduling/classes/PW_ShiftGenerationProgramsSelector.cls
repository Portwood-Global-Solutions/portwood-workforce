/**
 * Every query the Programs part of the ShiftGeneration service runs: programs with their roles,
 * roles with their requirements and skills, active requirements, and the shift totals a program
 * view shows. Every query runs in user mode with bind variables, so object, field, and sharing
 * access are enforced for the running user.
 */
public inherited sharing class PW_ShiftGenerationProgramsSelector {
    /** The most programs one list returns. */
    public static final Integer MAX_PROGRAMS = 2000;

    private static final String SHIFT_CANCELLED = 'Cancelled';

    /**
     * Reads programs by Id, each with its roles in name order.
     * @param programIds the program Ids
     * @return the programs the running user can see
     */
    public List<PW_Program__c> selectWithRolesById(Set<Id> programIds) {
        if (programIds == null || programIds.isEmpty()) {
            return new List<PW_Program__c>();
        }
        return [
            SELECT
                Id,
                Name,
                PW_Status__c,
                PW_Chapter__c,
                (SELECT Id, Name, PW_Visibility__c FROM PW_Roles__r ORDER BY Name ASC, Id ASC)
            FROM PW_Program__c
            WHERE Id IN :programIds
            WITH USER_MODE
            ORDER BY Name ASC, Id ASC
        ];
    }

    /**
     * Reads programs, each with its roles in name order, for one chapter or for every chapter.
     * @param chapterId the chapter to keep, or null for all programs
     * @return the programs the running user can see, in name order
     */
    public List<PW_Program__c> selectWithRoles(Id chapterId) {
        if (chapterId == null) {
            return [
                SELECT
                    Id,
                    Name,
                    PW_Status__c,
                    (SELECT Id, Name, PW_Visibility__c FROM PW_Roles__r ORDER BY Name ASC, Id ASC)
                FROM PW_Program__c
                WITH USER_MODE
                ORDER BY Name ASC, Id ASC
                LIMIT :MAX_PROGRAMS
            ];
        }
        return [
            SELECT
                Id,
                Name,
                PW_Status__c,
                (SELECT Id, Name, PW_Visibility__c FROM PW_Roles__r ORDER BY Name ASC, Id ASC)
            FROM PW_Program__c
            WHERE PW_Chapter__c = :chapterId
            WITH USER_MODE
            ORDER BY Name ASC, Id ASC
            LIMIT :MAX_PROGRAMS
        ];
    }

    /**
     * Reads one program's roles with their role requirements and role skills.
     * @param programId the program
     * @return the roles the running user can see
     */
    public List<PW_Role__c> selectRolesWithLinks(Id programId) {
        return [
            SELECT
                Id,
                Name,
                PW_Program__c,
                (SELECT Id, PW_Requirement__c FROM PW_Role_Requirements__r),
                (SELECT Id, PW_Skill__c FROM PW_Skills_Wanted__r)
            FROM PW_Role__c
            WHERE PW_Program__c = :programId
            WITH USER_MODE
            ORDER BY Name ASC, Id ASC
        ];
    }

    /**
     * Reads the active requirements among some Ids.
     * @param requirementIds the requirement Ids
     * @return the Ids of the active requirements the running user can see
     */
    public Set<Id> selectActiveRequirementIds(Set<Id> requirementIds) {
        if (requirementIds == null || requirementIds.isEmpty()) {
            return new Set<Id>();
        }
        return new Map<Id, PW_Requirement__c>(
                [
                    SELECT Id
                    FROM PW_Requirement__c
                    WHERE Id IN :requirementIds AND PW_Active__c = TRUE
                    WITH USER_MODE
                ]
            )
            .keySet();
    }

    /**
     * Counts each program's upcoming shifts that are not cancelled, and adds up their open spots.
     * @param programIds the programs
     * @param fromTime shifts starting at or after this time count as upcoming
     * @return one row per program with shifts: `programId`, `shifts`, and `openSpots`
     */
    public List<AggregateResult> selectUpcomingShiftTotals(Set<Id> programIds, Datetime fromTime) {
        if (programIds == null || programIds.isEmpty()) {
            return new List<AggregateResult>();
        }
        return [
            SELECT PW_Role__r.PW_Program__c programId, COUNT(Id) shifts, SUM(PW_Open_Spots__c) openSpots
            FROM PW_Shift__c
            WHERE
                PW_Role__r.PW_Program__c IN :programIds
                AND PW_Start__c >= :fromTime
                AND PW_Status__c != :SHIFT_CANCELLED
            WITH USER_MODE
            GROUP BY PW_Role__r.PW_Program__c
        ];
    }

    /**
     * Adds up the approved hours on each program's shifts.
     * @param programIds the programs
     * @return one row per program with shifts: `programId` and `hours`
     */
    public List<AggregateResult> selectApprovedHourTotals(Set<Id> programIds) {
        if (programIds == null || programIds.isEmpty()) {
            return new List<AggregateResult>();
        }
        return [
            SELECT PW_Role__r.PW_Program__c programId, SUM(PW_Approved_Hours__c) hours
            FROM PW_Shift__c
            WHERE PW_Role__r.PW_Program__c IN :programIds
            WITH USER_MODE
            GROUP BY PW_Role__r.PW_Program__c
        ];
    }
}
