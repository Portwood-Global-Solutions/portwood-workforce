/**
 * The Safety part of the Incidents service (INC-001): incident reports from the Console and the
 * lead roster, the safety officer's follow-up, and telling the safety contacts.
 *
 * Reports are saved through PW_IncidentsSafetySystem, because a reporter writes What Happened and
 * What Was Done but cannot read them back. Staff reports first check, as the caller, that they may
 * create incidents and can see the shift, event, and person they name; a lead's report first checks
 * that the lead runs the shift and the person named is on it (an Id outside the shift answers
 * PW_Error_Not_Found, as if it did not exist). A report's Location is the Shift's, else the
 * Event's, else the place the reporter picked. Lists run as the caller, so sharing and field
 * access decide what they see. Incidents are never shared and nobody has Modify All (A23), so a
 * follow-up checks, as the caller, that they may edit Incidents and their private details (safety
 * officers and admins), then reads and saves the incident through PW_IncidentsSafetySystem.
 */
public inherited sharing class PW_IncidentsSafetyService implements PW_IIncidentsSafetyService {
    private static final String SOURCE = 'PW_IncidentsSafetyService';
    private static final String STATUS_CLOSED = 'Closed';
    private static final String LABEL_NOT_FOUND = 'PW_Error_Not_Found';
    private static final String LABEL_NOT_YOUR_SHIFT = 'PW_Error_Hrs_Not_Your_Shift';
    private static final String LABEL_NEEDS_OUTCOME = 'PW_Error_Inc_Needs_Outcome';
    private static final List<SObjectField> PRIVATE_FIELDS = new List<SObjectField>{
        PW_Incident__c.PW_Description__c,
        PW_Incident__c.PW_Action_Taken__c,
        PW_Incident__c.PW_Medical_Care__c,
        PW_Incident__c.PW_Follow_Up_Notes__c,
        PW_Incident__c.PW_Outcome__c
    };

    /**
     * Files an incident from the Console and tells the safety contacts.
     * @param draft the Report an incident wizard's answers
     * @return the saved incident, without its private details
     */
    public PW_IncidentViewDto reportIncident(PW_IncidentDraftDto draft) {
        if (!Schema.SObjectType.PW_Incident__c.isCreateable()) {
            throw PW_Exception.notAuthorized('The caller may not create incidents');
        }
        PW_IncidentsSafetyChecks.checkDraft(draft);
        Set<Id> named = new Set<Id>{ draft.shiftId, draft.eventId, draft.locationId, draft.involvedContactId };
        named.remove(null);
        if (!named.isEmpty() && !PW_IncidentsSafetySelector.readable(named).containsAll(named)) {
            throw PW_Exception.notAuthorized('The caller cannot see a shift, event, place, or person the report names');
        }
        PW_Incident__c incident = PW_IncidentsSafetyViews.newIncident(draft);
        incident.PW_Location__c = PW_IncidentsSafetySystem.placeOf(draft.shiftId, draft.eventId) ?? draft.locationId;
        return saveAndTell(incident);
    }

    /**
     * A shift lead files an incident for a shift they lead.
     * @param identity the lead's resolved portal identity
     * @param draft the report
     * @return the saved incident, without its private details
     */
    public PW_IncidentViewDto reportLedIncident(PW_Identity identity, PW_IncidentDraftDto draft) {
        if (identity?.hasScope(PW_Identity.SCOPE_LEAD) != true) {
            throw PW_Exception.notAuthorized('The session lacks the lead scope');
        }
        PW_IncidentsSafetyChecks.checkDraft(draft);
        if (draft.shiftId == null) {
            throw PW_IncidentsSafetyChecks.invalid('A lead reports an incident for a shift');
        }
        PW_Shift__c shift = PW_IncidentsSafetySystem.shiftWithBooking(draft.shiftId, draft.involvedContactId);
        checkLedShift(identity, draft, shift);
        PW_Incident__c incident = PW_IncidentsSafetyViews.newIncident(draft);
        incident.PW_Event__c = shift.PW_Event__c;
        incident.PW_Location__c = shift.PW_Location__c;
        incident.PW_Reported_By__c = identity.contactId;
        return saveAndTell(incident);
    }

    /**
     * Incidents the caller can see that match the filter, newest first. The private details are
     * filled only for a caller who can read them (a safety officer or admin).
     * @param filter which incidents to show
     * @return the incidents, at most PW_IncidentsSafetySelector.MAX_ROWS
     */
    public List<PW_IncidentViewDto> listIncidents(PW_IncidentFilterDto filter) {
        PW_IncidentFilterDto picked = filter ?? new PW_IncidentFilterDto();
        PW_DateRangeDto range = picked.range ?? new PW_DateRangeDto();
        PW_IncidentsSafetySelector.Filter query = new PW_IncidentsSafetySelector.Filter();
        query.statuses = PW_IncidentsSafetyChecks.filterValues(picked.statuses, PW_Incident__c.PW_Status__c);
        query.severities = PW_IncidentsSafetyChecks.filterValues(picked.severities, PW_Incident__c.PW_Severity__c);
        query.fromTime = PW_IncidentsSafetyChecks.rangeStart(range);
        query.toTime = PW_IncidentsSafetyChecks.rangeEnd(range);
        List<PW_Incident__c> rows = PW_IncidentsSafetySelector.incidents(query);
        Map<Id, PW_Incident__c> details = rows.isEmpty() || !privateAccess(false)
            ? new Map<Id, PW_Incident__c>()
            : PW_IncidentsSafetySelector.details(new Map<Id, PW_Incident__c>(rows).keySet());
        List<PW_IncidentViewDto> views = new List<PW_IncidentViewDto>();
        for (PW_Incident__c row : rows) {
            views.add(PW_IncidentsSafetyViews.view(row, details.get(row.Id)));
        }
        return views;
    }

    /**
     * A safety officer's follow-up: a new status, a note added above the earlier ones, a follow-up
     * date, the outcome, and whether medical care was needed. Closing needs an outcome.
     * @param followUp the follow-up
     * @return the incident with its private details
     */
    public PW_IncidentViewDto updateIncident(PW_IncidentUpdateDto followUp) {
        if (!Schema.SObjectType.PW_Incident__c.isUpdateable() || !privateAccess(true)) {
            throw PW_Exception.notAuthorized('Only a safety officer or admin follows up an incident');
        }
        PW_IncidentsSafetyChecks.checkUpdate(followUp);
        PW_Incident__c current = PW_IncidentsSafetySystem.forFollowUp(followUp.incidentId);
        if (current == null) {
            throw new PW_Exception('No incident has this Id').withLabelKey(LABEL_NOT_FOUND);
        }
        PW_Incident__c change = new PW_Incident__c(
            Id = current.Id,
            PW_Status__c = followUp.status,
            PW_Outcome__c = PW_IncidentsSafetyChecks.blankToNull(followUp.outcome) ?? current.PW_Outcome__c,
            PW_Follow_Up_On__c = followUp.followUpDue ?? current.PW_Follow_Up_On__c,
            PW_Medical_Care__c = followUp.neededMedicalCare ?? current.PW_Medical_Care__c,
            PW_Follow_Up_Notes__c = PW_IncidentsSafetyViews.withNote(
                current.PW_Follow_Up_Notes__c,
                followUp.followUpNote
            )
        );
        if (change.PW_Status__c == STATUS_CLOSED && change.PW_Outcome__c == null) {
            throw new PW_Exception('Closing needs an outcome').withLabelKey(LABEL_NEEDS_OUTCOME);
        }
        PW_IncidentsSafetySystem.updateIncidents(new List<PW_Incident__c>{ change });
        PW_Incident__c saved = PW_IncidentsSafetySystem.forFollowUp(current.Id);
        return PW_IncidentsSafetyViews.view(saved, saved);
    }

    /**
     * Tells the safety contacts about new or escalated incidents, by email and in-app notification.
     * @param incidentIds the incidents
     * @return how many people were told
     */
    public Integer notifySafetyContacts(List<Id> incidentIds) {
        Set<Id> ids = new Set<Id>(incidentIds ?? new List<Id>());
        return PW_IncidentsSafetyAlerts.tell(PW_IncidentsSafetySystem.incidentsForAlert(ids));
    }

    private static void checkLedShift(PW_Identity identity, PW_IncidentDraftDto draft, PW_Shift__c shift) {
        if (shift?.PW_Lead_Contact__c != identity.contactId) {
            throw PW_Exception.validation(LABEL_NOT_YOUR_SHIFT, 'The lead does not run this shift');
        }
        Id personId = draft.involvedContactId;
        Boolean personOnShift =
            personId == null ||
            personId == identity.contactId ||
            !shift.PW_Assignments__r.isEmpty();
        if (!personOnShift || (draft.eventId != null && draft.eventId != shift.PW_Event__c)) {
            throw new PW_Exception('The report names a person or event outside the shift')
                .withLabelKey(LABEL_NOT_FOUND);
        }
    }

    /**
     * Saves a report, then tells the safety contacts. The report is kept even when nobody could be
     * told; the failure is logged for the admin.
     * @param incident the new incident
     * @return the saved incident, without its private details
     */
    private static PW_IncidentViewDto saveAndTell(PW_Incident__c incident) {
        PW_IncidentsSafetySystem.insertIncidents(new List<PW_Incident__c>{ incident });
        List<PW_Incident__c> saved = PW_IncidentsSafetySystem.incidentsForAlert(new Set<Id>{ incident.Id });
        try {
            PW_IncidentsSafetyAlerts.tell(saved);
        } catch (PW_Exception error) {
            PW_ErrorLog.log(SOURCE, error, incident.Id);
        }
        return PW_IncidentsSafetyViews.view(saved[0], null);
    }

    private static Boolean privateAccess(Boolean toEdit) {
        for (SObjectField field : PRIVATE_FIELDS) {
            DescribeFieldResult describe = field.getDescribe();
            if (!(toEdit ? describe.isUpdateable() : describe.isAccessible())) {
                return false;
            }
        }
        return true;
    }
}
