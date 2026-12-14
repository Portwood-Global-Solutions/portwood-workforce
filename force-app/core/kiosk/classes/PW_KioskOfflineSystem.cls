/**
 * Record access for the kiosk's and the lead's offline roster: shifts with their people, the kiosk
 * device, and the assignments an offline replay changes.
 *
 * Why system mode and without sharing: these operations are called by the portal guest user (a
 * shift lead's or a kiosk's portal session), who holds no object permissions and no sharing by
 * design (see the guest-safe endpoint standards). PW_KioskOfflineService resolves the session
 * first and filters every read and write to the shifts the lead leads, or to the kiosk's own place
 * and day; this class never takes a decision from the client and returns records only to that
 * service, which answers with allow-listed DTOs.
 */
public without sharing class PW_KioskOfflineSystem {
    /** Assignment statuses that belong on a roster. */
    public static final Set<String> ROSTER_STATUSES = new Set<String>{
        'Confirmed',
        'Checked In',
        'Completed',
        'No Show'
    };
    private static final Integer MAX_ROWS = 2000;

    /**
     * One shift with the people on its roster.
     * @param shiftId the shift
     * @return the shift, or null
     */
    public static PW_Shift__c shiftWithRoster(Id shiftId) {
        List<PW_Shift__c> shifts = shiftsWithRoster(new Set<Id>{ shiftId });
        return shifts.isEmpty() ? null : shifts[0];
    }

    /**
     * The shifts that start in a window at a place.
     * @param places locations or events
     * @param fromTime the window's start
     * @param toTime the window's end
     * @return the shifts' Ids
     */
    public static Set<Id> shiftIdsAt(Set<Id> places, Datetime fromTime, Datetime toTime) {
        return new Map<Id, PW_Shift__c>(
                [
                    SELECT Id
                    FROM PW_Shift__c
                    WHERE
                        (PW_Location__c IN :places
                        OR PW_Event__c IN :places)
                        AND PW_Start__c >= :fromTime
                        AND PW_Start__c < :toTime
                    WITH SYSTEM_MODE
                    LIMIT :MAX_ROWS
                ]
            )
            .keySet();
    }

    /**
     * Shifts with the people on their rosters.
     * @param shiftIds the shifts
     * @return the shifts, by start
     */
    public static List<PW_Shift__c> shiftsWithRoster(Set<Id> shiftIds) {
        return [
            SELECT
                Id,
                Name,
                PW_Start__c,
                PW_Lead_Contact__c,
                PW_Location__r.PW_Time_Zone__c,
                (
                    SELECT
                        Id,
                        PW_Status__c,
                        PW_Contact__c,
                        PW_Contact__r.FirstName,
                        PW_Contact__r.LastName,
                        PW_Contact__r.PW_Emergency_Contact_Name__c,
                        PW_Contact__r.PW_Emergency_Contact_Phone__c,
                        PW_Contact__r.PW_Emergency_Contact_Relation__c,
                        PW_Check_In_Time__c,
                        PW_Check_Out_Time__c,
                        PW_Hours__c
                    FROM PW_Assignments__r
                    WHERE PW_Status__c IN :ROSTER_STATUSES
                    ORDER BY PW_Contact__r.LastName ASC, PW_Contact__r.FirstName ASC, Id ASC
                )
            FROM PW_Shift__c
            WHERE Id IN :shiftIds
            WITH SYSTEM_MODE
            ORDER BY PW_Start__c ASC, Id ASC
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * An Active kiosk device, with its place and time zone.
     * @param deviceId the kiosk the session was issued for
     * @return the device, or null when it is gone or retired
     */
    public static PW_Kiosk_Device__c activeDevice(Id deviceId) {
        List<PW_Kiosk_Device__c> devices = [
            SELECT Id, PW_Location__c, PW_Event__c, PW_Location__r.PW_Time_Zone__c
            FROM PW_Kiosk_Device__c
            WHERE Id = :deviceId AND PW_Active__c = TRUE
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        return devices.isEmpty() ? null : devices[0];
    }

    /**
     * Assignments to replay offline actions on, locked so two replays apply one at a time.
     * @param assignmentIds the assignments
     * @return the assignments by Id, with their shift's lead, place, and start
     */
    public static Map<Id, PW_Assignment__c> assignmentsForUpdate(Set<Id> assignmentIds) {
        return new Map<Id, PW_Assignment__c>(
            [
                SELECT
                    Id,
                    PW_Status__c,
                    PW_Contact__c,
                    PW_Shift__c,
                    PW_Shift__r.PW_Lead_Contact__c,
                    PW_Shift__r.PW_Location__c,
                    PW_Shift__r.PW_Event__c,
                    PW_Shift__r.PW_Start__c,
                    PW_Shift__r.PW_Role__r.PW_Program__r.PW_Hours_Approval_Mode__c,
                    PW_Check_In_Time__c,
                    PW_Check_Out_Time__c,
                    PW_Hours__c,
                    PW_Hours_Status__c,
                    PW_Offline_Refs__c
                FROM PW_Assignment__c
                WHERE Id IN :assignmentIds
                WITH SYSTEM_MODE
                LIMIT :MAX_ROWS
                FOR UPDATE
            ]
        );
    }

    /**
     * Saves replayed assignments and publishes their Assignment Changed events, in order.
     * @param assignments the changed assignments
     * @param events one event per applied action, in the order the actions happened
     */
    public static void save(List<PW_Assignment__c> assignments, List<PW_Assignment_Changed__e> events) {
        Database.update(assignments, AccessLevel.SYSTEM_MODE);
        if (!events.isEmpty()) {
            EventBus.publish(events);
        }
    }
}
