/**
 * System-mode reads and writes for a shift lead approving hours in the portal.
 *
 * Why without sharing and system mode: in small org mode the portal runs as the site guest user,
 * which by design has no object or field access and no sharing (CLAUDE.md, guest-safe endpoints),
 * yet a lead must see and decide the hours on the shifts they lead. The generated
 * PW_GuestHoursResource resolves the session through PW_IdentityResolver and checks its lead scope
 * before PW_HoursApprovalService runs; the service then checks that the signed-in Contact is the
 * Lead Volunteer of every shift read here, and that the program lets leads approve, before it
 * returns or changes anything. Values always go in bind variables.
 */
public without sharing class PW_HoursApprovalSystem {
    private static final Integer MAX_ROWS = 2000;

    /**
     * Reads one shift with its lead and who approves its program's hours.
     * @param shiftId the shift the client sent
     * @return the shift, or null
     */
    public PW_Shift__c ledShift(Id shiftId) {
        List<PW_Shift__c> found = [
            SELECT Id, Name, PW_Lead_Contact__c, PW_Role__r.PW_Program__r.PW_Hours_Approval_Mode__c
            FROM PW_Shift__c
            WHERE Id = :shiftId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        return found.isEmpty() ? null : found[0];
    }

    /**
     * Reads the shift hours waiting for approval on one shift.
     * @param shiftId the shift, already checked against the signed-in lead
     * @return the Assignments with hours waiting
     */
    public List<PW_Assignment__c> waitingOnShift(Id shiftId) {
        return [
            SELECT
                Id,
                PW_Contact__c,
                PW_Contact__r.Name,
                PW_Hours__c,
                PW_Hours_Status__c,
                PW_Shift__c,
                PW_Shift__r.Name,
                PW_Shift__r.PW_Start__c,
                PW_Shift__r.PW_End__c
            FROM PW_Assignment__c
            WHERE
                PW_Shift__c = :shiftId
                AND PW_Hours__c != NULL
                AND (PW_Hours_Status__c = 'Pending'
                OR PW_Hours_Status__c = NULL)
            WITH SYSTEM_MODE
            ORDER BY PW_Contact__r.Name, Id
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * Reads Assignments a lead asks to decide, with each shift's lead and who approves its hours.
     * @param assignmentIds the Assignments the client sent
     * @return the Assignments
     */
    public List<PW_Assignment__c> ledShiftHours(Set<Id> assignmentIds) {
        return [
            SELECT
                Id,
                PW_Contact__c,
                PW_Hours__c,
                PW_Hours_Status__c,
                PW_Shift__r.PW_Lead_Contact__c,
                PW_Shift__r.PW_Role__r.PW_Program__r.PW_Hours_Approval_Mode__c
            FROM PW_Assignment__c
            WHERE Id IN :assignmentIds
            WITH SYSTEM_MODE
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * Saves a lead's decisions, each on its own.
     * @param changes the Assignments, already checked against the signed-in lead
     * @return one result per change
     */
    public List<Database.SaveResult> saveDecisions(List<SObject> changes) {
        return Database.update(changes, false, AccessLevel.SYSTEM_MODE);
    }
}
