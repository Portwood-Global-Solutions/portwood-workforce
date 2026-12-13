/**
 * The Safety part's reads and writes that cannot run as the caller (INC-001).
 *
 * Without sharing, in system mode, because:
 * - a reporter writes What Happened, What Was Done, and Needed Medical Care but may not read or
 *   edit them (only the safety officer and admin can), so a report is saved here after the service
 *   checked the caller may create Incidents;
 * - a shift lead reports from the portal as the site guest user, who has no object access; the
 *   service first checks the lead's session and that the lead runs the shift;
 * - a safety officer follows up every incident but has no Modify All, and incidents are private to
 *   whoever reported them and never shared (A23); the service first checks the caller may edit
 *   Incidents and their private details (safety officers and admins), then reads and saves here;
 * - a report's Location comes from its shift or event, whose place the reporter may not read;
 * - telling the safety contacts reads every incident named and who holds the Safety Officer
 *   permission set group, whoever reported it.
 * Nothing here decides who may act; each method's caller has already checked.
 */
public without sharing class PW_IncidentsSafetySystem {
    /** The permission set group whose active members get incident alerts. */
    public static final String SAFETY_OFFICER_GROUP = 'PW_Safety_Officer';
    /** The custom notification type for in-app alerts. */
    public static final String ALERT_TYPE = 'PW_Safety_Alert';
    private static final String CANCELLED = 'Cancelled';

    /**
     * Saves new incidents.
     * @param incidents the incidents to insert
     */
    public static void insertIncidents(List<PW_Incident__c> incidents) {
        Database.insert(incidents, AccessLevel.SYSTEM_MODE);
    }

    /**
     * Saves a safety officer's follow-up.
     * @param incidents the changed incidents
     */
    public static void updateIncidents(List<PW_Incident__c> incidents) {
        Database.update(incidents, AccessLevel.SYSTEM_MODE);
    }

    /**
     * One incident with everything a safety officer's follow-up changes and shows. Read in system
     * mode, because incidents are private to whoever reported them; the service first checked the
     * caller may edit Incidents and their private details.
     * @param incidentId the incident
     * @return the incident, or null when it is gone
     */
    public static PW_Incident__c forFollowUp(Id incidentId) {
        List<PW_Incident__c> incidents = [
            SELECT
                Id,
                Name,
                PW_Incident_Type__c,
                PW_Severity__c,
                PW_Status__c,
                PW_Occurred_At__c,
                PW_Follow_Up_On__c,
                PW_Shift__r.Name,
                PW_Shift__r.PW_Event__r.Name,
                PW_Event__r.Name,
                PW_Reported_By__r.Name,
                CreatedBy.Name,
                PW_Description__c,
                PW_Action_Taken__c,
                PW_Medical_Care__c,
                PW_Follow_Up_Notes__c,
                PW_Outcome__c
            FROM PW_Incident__c
            WHERE Id = :incidentId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        return incidents.isEmpty() ? null : incidents[0];
    }

    /**
     * Where a reported incident happened: the shift's Location, else its event's, else the named
     * event's. The service first checked the reporter can see the shift and event.
     * @param shiftId the shift, or null
     * @param eventId the event, or null
     * @return the Location, or null when none of them has one
     */
    public static Id placeOf(Id shiftId, Id eventId) {
        Id placeId;
        Id fromEvent = eventId;
        if (shiftId != null) {
            for (PW_Shift__c shift : [
                SELECT PW_Location__c, PW_Event__c, PW_Event__r.PW_Location__c
                FROM PW_Shift__c
                WHERE Id = :shiftId
                WITH SYSTEM_MODE
                LIMIT 1
            ]) {
                placeId = shift.PW_Location__c ?? shift.PW_Event__r?.PW_Location__c;
                fromEvent = shift.PW_Event__c == null ? eventId : null;
            }
        }
        if (placeId == null && fromEvent != null) {
            for (PW_Event__c event : [
                SELECT PW_Location__c
                FROM PW_Event__c
                WHERE Id = :fromEvent
                WITH SYSTEM_MODE
                LIMIT 1
            ]) {
                placeId = event.PW_Location__c;
            }
        }
        return placeId;
    }

    /**
     * A shift with its lead, event, and place, and the one person's live booking on it, so a lead's
     * report is checked in one query.
     * @param shiftId the shift
     * @param contactId the person named as involved, or null
     * @return the shift, or null when there is none
     */
    public static PW_Shift__c shiftWithBooking(Id shiftId, Id contactId) {
        List<PW_Shift__c> shifts = [
            SELECT
                Id,
                Name,
                PW_Lead_Contact__c,
                PW_Lead_Contact__r.Name,
                PW_Event__c,
                PW_Event__r.Name,
                PW_Location__c,
                PW_Location__r.Name,
                (
                    SELECT Id
                    FROM PW_Assignments__r
                    WHERE PW_Contact__c = :contactId AND PW_Contact__c != NULL AND PW_Status__c != :CANCELLED
                    LIMIT 1
                )
            FROM PW_Shift__c
            WHERE Id = :shiftId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        return shifts.isEmpty() ? null : shifts[0];
    }

    /**
     * Incidents with what an alert or a reporter's answer shows, and no private details. Read in
     * system mode because the reporter may not see a shift's event or place, and a lead reports as
     * the site guest user.
     * @param incidentIds the incidents
     * @return the incidents, newest first
     */
    public static List<PW_Incident__c> incidentsForAlert(Set<Id> incidentIds) {
        return [
            SELECT
                Id,
                Name,
                PW_Incident_Type__c,
                PW_Severity__c,
                PW_Status__c,
                PW_Occurred_At__c,
                PW_Follow_Up_On__c,
                PW_Shift__r.Name,
                PW_Shift__r.PW_Event__r.Name,
                PW_Shift__r.PW_Location__r.Name,
                PW_Event__r.Name,
                PW_Location__r.Name,
                PW_Reported_By__r.Name,
                CreatedBy.Name
            FROM PW_Incident__c
            WHERE Id IN :incidentIds
            WITH SYSTEM_MODE
            ORDER BY PW_Occurred_At__c DESC
        ];
    }

    /**
     * The active users in the Safety Officer permission set group.
     * @return their user Ids
     */
    public static Set<Id> safetyOfficerIds() {
        Set<Id> userIds = new Set<Id>();
        for (PermissionSetAssignment assignment : [
            SELECT AssigneeId
            FROM PermissionSetAssignment
            WHERE PermissionSetGroup.DeveloperName = :SAFETY_OFFICER_GROUP AND Assignee.IsActive = TRUE
            WITH SYSTEM_MODE
        ]) {
            userIds.add(assignment.AssigneeId);
        }
        return userIds;
    }

    /**
     * The in-app alert type, when the org has it.
     * @return its Id, or null
     */
    public static Id alertTypeId() {
        List<CustomNotificationType> types = [
            SELECT Id
            FROM CustomNotificationType
            WHERE DeveloperName = :ALERT_TYPE
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        return types.isEmpty() ? null : types[0].Id;
    }
}
