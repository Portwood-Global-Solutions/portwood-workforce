/**
 * Every query the Safety part runs as the caller (INC-001), with bind variables and WITH USER_MODE,
 * so sharing and field access decide what comes back. The private details are read in their own
 * query, run only for a caller who can read them.
 */
public inherited sharing class PW_IncidentsSafetySelector {
    /** The most incidents one list returns. */
    public static final Integer MAX_ROWS = 500;

    /**
     * The records the caller can read, from the sharing and object access Salesforce works out for
     * them, so a report names only a shift, event, or person the reporter can see.
     * @param recordIds the records, at most 200
     * @return the ones the caller can read
     */
    public static Set<Id> readable(Set<Id> recordIds) {
        Id userId = UserInfo.getUserId();
        Set<Id> readable = new Set<Id>();
        for (UserRecordAccess access : [
            SELECT RecordId, HasReadAccess
            FROM UserRecordAccess
            WHERE UserId = :userId AND RecordId IN :recordIds
            WITH USER_MODE
        ]) {
            if (access.HasReadAccess) {
                readable.add(access.RecordId);
            }
        }
        return readable;
    }

    /**
     * The incidents the caller can see that match a filter, newest first, without private details.
     * @param filter the statuses, severities, and Happened At window to show
     * @return the incidents
     */
    public static List<PW_Incident__c> incidents(Filter filter) {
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
                PW_Event__r.Name,
                PW_Reported_By__r.Name,
                CreatedBy.Name
            FROM PW_Incident__c
            WHERE
                PW_Status__c IN :filter.statuses
                AND PW_Severity__c IN :filter.severities
                AND PW_Occurred_At__c >= :filter.fromTime
                AND PW_Occurred_At__c < :filter.toTime
            WITH USER_MODE
            ORDER BY PW_Occurred_At__c DESC, Name DESC
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * The private details of incidents, for a caller who can read them.
     * @param incidentIds the incidents
     * @return the incidents with What Happened, What Was Done, Needed Medical Care, Follow-Up Notes, and Outcome
     */
    public static Map<Id, PW_Incident__c> details(Set<Id> incidentIds) {
        return new Map<Id, PW_Incident__c>(
            [
                SELECT
                    Id,
                    PW_Description__c,
                    PW_Action_Taken__c,
                    PW_Medical_Care__c,
                    PW_Follow_Up_Notes__c,
                    PW_Outcome__c
                FROM PW_Incident__c
                WHERE Id IN :incidentIds
                WITH USER_MODE
            ]
        );
    }

    /**
     * One incident with everything a safety officer's follow-up changes and shows.
     * @param incidentId the incident
     * @return the incident, or null when the caller cannot see it or it is gone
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
            WITH USER_MODE
            LIMIT 1
        ];
        return incidents.isEmpty() ? null : incidents[0];
    }

    /** Which incidents a list shows. */
    public class Filter {
        /** The statuses to show. */
        public Set<String> statuses;
        /** The severities to show. */
        public Set<String> severities;
        /** The earliest Happened At. */
        public Datetime fromTime;
        /** The moment after the latest Happened At. */
        public Datetime toTime;
    }
}
