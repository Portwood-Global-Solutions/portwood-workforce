/**
 * Turns Safety requests into Incident records and Incident records into views (INC-001). Touches
 * no data.
 */
public inherited sharing class PW_IncidentsSafetyViews {
    private static final String STATUS_OPEN = 'Open';
    private static final String NOTE_GAP = '\n\n';

    /**
     * A new Open incident from a report.
     * @param draft the checked report
     * @return the incident to save
     */
    public static PW_Incident__c newIncident(PW_IncidentDraftDto draft) {
        return new PW_Incident__c(
            PW_Shift__c = draft.shiftId,
            PW_Event__c = draft.eventId,
            PW_Location__c = draft.locationId,
            PW_Contact__c = draft.involvedContactId,
            PW_Occurred_At__c = draft.occurredAt,
            PW_Incident_Type__c = draft.kind,
            PW_Severity__c = draft.severity,
            PW_Anyone_Hurt__c = draft.anyoneHurt,
            PW_Status__c = STATUS_OPEN,
            PW_Description__c = draft.description.trim(),
            PW_Action_Taken__c = PW_IncidentsSafetyChecks.blankToNull(draft.whatWasDone)
        );
    }

    /**
     * The follow-up notes with a new note on top: today's date, who wrote it, and the note. The
     * earlier notes stay as they were, below it.
     * @param earlier the notes so far, or blank
     * @param note the new note, or blank for none
     * @return the notes to save
     * @throws PW_Exception.ValidationException when the notes would no longer fit
     */
    public static String withNote(String earlier, String note) {
        String text = PW_IncidentsSafetyChecks.blankToNull(note);
        if (text == null) {
            return earlier;
        }
        String notes = String.valueOf(Date.today()) + ' ' + UserInfo.getName() + ': ' + text;
        notes += String.isBlank(earlier) ? '' : NOTE_GAP + earlier;
        if (notes.length() > PW_IncidentsSafetyChecks.TEXT_MAX) {
            throw PW_IncidentsSafetyChecks.invalid('The follow-up notes are full');
        }
        return notes;
    }

    /**
     * An incident as staff see it.
     * @param row the incident, with its shift, event, and reporter names
     * @param details the same incident's private details, or null when the caller may not see them
     * @return the view
     */
    public static PW_IncidentViewDto view(PW_Incident__c row, PW_Incident__c details) {
        PW_IncidentViewDto dto = new PW_IncidentViewDto();
        dto.incidentId = row.Id;
        dto.name = row.Name;
        dto.kind = row.PW_Incident_Type__c;
        dto.severity = row.PW_Severity__c;
        dto.status = row.PW_Status__c;
        dto.occurredAt = row.PW_Occurred_At__c;
        dto.shiftName = row.PW_Shift__r?.Name;
        dto.eventName = row.PW_Event__r?.Name ?? row.PW_Shift__r?.PW_Event__r?.Name;
        dto.reportedByName = row.PW_Reported_By__r?.Name ?? row.CreatedBy?.Name;
        dto.followUpDue = row.PW_Follow_Up_On__c;
        if (details != null) {
            dto.whatHappened = details.PW_Description__c;
            dto.whatWasDone = details.PW_Action_Taken__c;
            dto.neededMedicalCare = details.PW_Medical_Care__c;
            dto.followUpNotes = details.PW_Follow_Up_Notes__c;
            dto.outcome = details.PW_Outcome__c;
        }
        return dto;
    }
}
