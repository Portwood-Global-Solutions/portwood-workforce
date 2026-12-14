/**
 * Record access for the waitlist where no staff user is behind the request.
 *
 * Why system mode and without sharing: `promoteNext` runs after a booking is cancelled or a shift
 * grows, often inside a portal request made as the site guest user, who holds no object
 * permissions or sharing by design (CLAUDE.md, guest-safe endpoints). Filling the spot still has to
 * read the line and confirm the next person. `getMyWaitlistPlace` is a portal read for a resolved
 * identity. Only `PW_WaitlistCoreService` calls this class. Every query filters by Ids the service
 * passes (shifts it was asked about, or the resolved identity's Contact), and nothing here is
 * returned to a client: the service copies allow-listed fields into DTOs.
 */
public without sharing class PW_WaitlistCoreSystem {
    private static final Set<String> BOOKED = new Set<String>{ 'Confirmed', 'Checked In' };

    /**
     * Shifts by Id, with what a promotion needs to know about spots.
     * @param shiftIds the shifts
     * @return the shifts
     */
    public static List<PW_Shift__c> shiftsById(Set<Id> shiftIds) {
        return [
            SELECT
                Id,
                Name,
                PW_Start__c,
                PW_End__c,
                PW_Status__c,
                PW_Open_Ended__c,
                PW_Open_Spots__c,
                PW_Location__r.Name
            FROM PW_Shift__c
            WHERE Id IN :shiftIds
            WITH SYSTEM_MODE
        ];
    }

    /**
     * The people in line for some shifts, in line order.
     * @param shiftIds the shifts
     * @return the waitlisted Assignments
     */
    public static List<PW_Assignment__c> linesFor(Set<Id> shiftIds) {
        return [
            SELECT Id, PW_Shift__c, PW_Contact__c, PW_Status__c, PW_Waitlist_Position__c, CreatedDate
            FROM PW_Assignment__c
            WHERE PW_Status__c = :PW_WaitlistCoreService.WAITLISTED AND PW_Shift__c IN :shiftIds
            WITH SYSTEM_MODE
            ORDER BY PW_Shift__c, PW_Waitlist_Position__c ASC NULLS LAST, CreatedDate ASC, Id ASC
        ];
    }

    /**
     * Bookings these people already hold on shifts that touch a time range, for the overlap check.
     * @param contactIds the people in line
     * @param rangeStart the earliest start among the shifts being filled
     * @param rangeEnd the latest end among the shifts being filled
     * @return the bookings, with their shift's start and end
     */
    public static List<PW_Assignment__c> bookingsBetween(Set<Id> contactIds, Datetime rangeStart, Datetime rangeEnd) {
        return [
            SELECT PW_Contact__c, PW_Shift__c, PW_Shift__r.PW_Start__c, PW_Shift__r.PW_End__c
            FROM PW_Assignment__c
            WHERE
                PW_Contact__c IN :contactIds
                AND PW_Status__c IN :BOOKED
                AND PW_Shift__r.PW_Start__c < :rangeEnd
                AND PW_Shift__r.PW_End__c > :rangeStart
            WITH SYSTEM_MODE
        ];
    }

    /**
     * The Assignments already told they were skipped (one PW_Waitlist_Skipped email each).
     * @param assignmentIds the Assignments skipped in this pass
     * @return their Ids, as the text the message stores
     */
    public static Set<String> alreadyToldSkipped(Set<String> assignmentIds) {
        Set<String> told = new Set<String>();
        for (PW_Message__c message : [
            SELECT PW_Related_Record_Id__c
            FROM PW_Message__c
            WHERE
                PW_Related_Record_Id__c IN :assignmentIds
                AND PW_Template_Name__c = :PW_WaitlistCoreService.SKIPPED_TEMPLATE
            WITH SYSTEM_MODE
        ]) {
            told.add(message.PW_Related_Record_Id__c);
        }
        return told;
    }

    /**
     * Saves promotions and new line positions.
     * @param assignments the changed Assignments
     */
    public static void saveAssignments(List<PW_Assignment__c> assignments) {
        Database.update(assignments, AccessLevel.SYSTEM_MODE);
    }

    /**
     * One person's own waitlisted Assignment on a shift, never anyone else's.
     * @param contactId the resolved identity's Contact
     * @param shiftId the shift asked about
     * @return the Assignment, or none
     */
    public static List<PW_Assignment__c> myPlace(Id contactId, Id shiftId) {
        return [
            SELECT Id, PW_Shift__c
            FROM PW_Assignment__c
            WHERE
                PW_Contact__c = :contactId
                AND PW_Shift__c = :shiftId
                AND PW_Status__c = :PW_WaitlistCoreService.WAITLISTED
            WITH SYSTEM_MODE
            LIMIT 1
        ];
    }
}
