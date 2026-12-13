/**
 * The shift lead and self check-in paths of the Roster part of the Hours service (HRS-001).
 *
 * Without sharing and in system mode because leads and volunteers come from the portal as the
 * site's guest user (or a portal user), who has no access to Shifts, Assignments, or Contacts. It
 * makes up for that itself: every call first requires the scope the resolved identity holds, then
 * touches only shifts whose Lead Volunteer is that person (lead tools) or that person's own booking
 * (self check-in). Ids from the client are never trusted: an Id that is not an Assignment, or a
 * shift that cannot be found, answers PW_Error_Hrs_Not_Your_Shift (A21); only a session without
 * the scope answers PW_Error_Not_Authorized.
 */
public without sharing class PW_HoursRosterSystem {
    private static final String LABEL_NOT_YOUR_SHIFT = 'PW_Error_Hrs_Not_Your_Shift';

    private final PW_HoursRosterSelector selector = new PW_HoursRosterSelector(AccessLevel.SYSTEM_MODE);

    /**
     * Hours.applyLedRosterActions: check-in, check-out, no-show, and undo on shifts the lead leads.
     * @param identity the resolved portal identity, which needs the lead scope
     * @param actions the roster taps, at most 200
     * @return one result per action, in order
     */
    public List<PW_RosterActionResultDto> applyLedRosterActions(
        PW_Identity identity,
        List<PW_RosterActionDto> actions
    ) {
        requireScope(identity, PW_Identity.SCOPE_LEAD);
        List<PW_RosterActionResultDto> results = new List<PW_RosterActionResultDto>();
        if (actions == null || actions.isEmpty()) {
            return results;
        }
        Map<Id, PW_Assignment__c> records = ledRecords(identity, actions);
        PW_HoursRosterRun run = new PW_HoursRosterRun(records).inMode(AccessLevel.SYSTEM_MODE);
        for (PW_RosterActionDto action : actions) {
            results.add(run.apply(action));
        }
        run.save(results);
        return results;
    }

    /**
     * Hours.addLedWalkIn: a walk-in on a shift the lead leads, today.
     * @param identity the resolved portal identity, which needs the lead scope
     * @param request the walk-in's details
     * @return the person, their assignment, and whether they still need to sign a waiver
     */
    public PW_WalkInResultDto addLedWalkIn(PW_Identity identity, PW_WalkInRequestDto request) {
        requireScope(identity, PW_Identity.SCOPE_LEAD);
        PW_HoursRosterChecks.checkWalkIn(request);
        PW_Shift__c shift = ledShift(identity, selector.selectShift(request.shiftId));
        if (PW_HoursRosterRules.daysFromToday(shift) != 0) {
            throw PW_Exception.validation(PW_HoursRosterRules.LABEL_NOT_TODAY, 'Walk-ins are added on the day');
        }
        return new PW_HoursRosterWalkIn(selector, shift.Id).inMode(AccessLevel.SYSTEM_MODE).add(request);
    }

    /**
     * Hours.closeOutLedShift: the lead closes out a shift they lead, on its day.
     * @param identity the resolved portal identity, which needs the lead scope
     * @param request the Close out answers
     * @return what closing out did
     */
    public PW_CloseOutResultDto closeOutLedShift(PW_Identity identity, PW_CloseOutRequestDto request) {
        requireScope(identity, PW_Identity.SCOPE_LEAD);
        PW_HoursRosterChecks.checkCloseOut(request);
        PW_Shift__c shift = ledShift(identity, selector.selectShiftWithRoster(request.shiftId));
        if (PW_HoursRosterRules.daysFromToday(shift) != 0) {
            throw PW_Exception.validation(PW_HoursRosterRules.LABEL_NOT_TODAY, 'Close out on the day');
        }
        return new PW_HoursRosterCloseOut(shift).inMode(AccessLevel.SYSTEM_MODE).run(request);
    }

    /**
     * Hours.selfCheckIn: the signed-in person checks in on their own booking with the shift's code.
     * @param identity the resolved portal identity, which needs the self scope
     * @param request the scanned code and, inside a geofence, where they are
     * @return their booking after the check-in
     */
    public PW_RosterActionResultDto selfCheckIn(PW_Identity identity, PW_SelfCheckInRequestDto request) {
        requireScope(identity, PW_Identity.SCOPE_SELF);
        return new PW_HoursSelfCheckIn(selector, identity.contactId).checkIn(request);
    }

    // The Assignments the actions name, each on a shift the lead leads.
    private Map<Id, PW_Assignment__c> ledRecords(PW_Identity identity, List<PW_RosterActionDto> actions) {
        if (actions.size() > PW_HoursRosterRules.MAX_ITEMS) {
            throw new PW_Exception('applyLedRosterActions takes at most 200 actions')
                .withLabelKey(PW_HoursRosterRules.LABEL_TOO_MANY);
        }
        Set<Id> ids = new Set<Id>();
        for (PW_RosterActionDto action : actions) {
            ids.add(action?.assignmentId);
        }
        Map<Id, PW_Assignment__c> records = selector.selectForRoster(ids);
        if (ids.contains(null) || records.size() != ids.size()) {
            throw notYours('A roster action names something that is not an Assignment');
        }
        for (PW_Assignment__c record : records.values()) {
            requireLead(identity, record.PW_Shift__r.PW_Lead_Contact__c);
        }
        return records;
    }

    private static void requireScope(PW_Identity identity, String scope) {
        if (identity == null || identity.contactId == null || !identity.hasScope(scope)) {
            throw PW_Exception.notAuthorized('The session does not have the ' + scope + ' scope');
        }
    }

    private static PW_Shift__c ledShift(PW_Identity identity, PW_Shift__c shift) {
        if (shift == null) {
            throw notYours('No such shift');
        }
        requireLead(identity, shift.PW_Lead_Contact__c);
        return shift;
    }

    private static void requireLead(PW_Identity identity, Id leadContactId) {
        if (leadContactId != identity.contactId) {
            throw notYours('The shift has another lead');
        }
    }

    // A21: anything that is not the lead's own shift answers Not Your Shift, so it never reads as
    // an expired session and never signs the lead out.
    private static PW_Exception notYours(String detail) {
        return new PW_Exception(detail).withLabelKey(LABEL_NOT_YOUR_SHIFT);
    }
}
