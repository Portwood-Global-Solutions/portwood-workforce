/**
 * The Roster part of the Hours service (score/contracts/hours.yaml): staff check people in and
 * out, mark no-shows, add walk-ins, and close out a shift so hours are recorded on each
 * Assignment (Hours and Hours Status, decision D4). Runs in user mode, so a user sees and changes
 * only what their Portwood permission sets and sharing allow.
 *
 * "The day of the shift" is the shift's start date in the time zone of the shift's location, else
 * the role's location, else Default Time Zone in Portwood Settings, else the running user's
 * (PW_HoursRosterRules). The work is done by PW_HoursRosterRun, PW_HoursRosterWalkIn, and
 * PW_HoursRosterCloseOut. The shift lead and self check-in operations come in a later slice and
 * still answer PW_Error_Not_Implemented.
 */
public with sharing class PW_HoursRosterService implements PW_IHoursRosterService {
    private final PW_HoursRosterSelector selector = new PW_HoursRosterSelector();

    /**
     * Staff check people in, out, or mark no-shows. Each action answers on its own: a refused
     * action carries an errorKey and changes nothing. A no-show queues Waitlist.promoteNext for
     * its shift after the changes commit.
     * @param actions the roster taps, at most 200
     * @return one result per action, in order
     */
    public List<PW_RosterActionResultDto> applyRosterActions(List<PW_RosterActionDto> actions) {
        List<PW_RosterActionResultDto> results = new List<PW_RosterActionResultDto>();
        if (actions == null || actions.isEmpty()) {
            return results;
        }
        if (actions.size() > PW_HoursRosterRules.MAX_ITEMS) {
            throw new PW_Exception('applyRosterActions takes at most 200 actions')
                .withLabelKey(PW_HoursRosterRules.LABEL_TOO_MANY);
        }
        PW_HoursRosterRules.requireRosterAccess();
        Set<Id> ids = new Set<Id>();
        for (PW_RosterActionDto action : actions) {
            ids.add(action?.assignmentId);
        }
        ids.remove(null);
        PW_HoursRosterRun run = new PW_HoursRosterRun(selector.selectForRoster(ids));
        for (PW_RosterActionDto action : actions) {
            results.add(run.apply(action));
        }
        run.save(results);
        return results;
    }

    /**
     * Not built yet: comes with the shift lead tools.
     * @param identity the resolved portal identity
     * @param actions the roster taps
     * @return never returns
     */
    public List<PW_RosterActionResultDto> applyLedRosterActions(
        PW_Identity identity,
        List<PW_RosterActionDto> actions
    ) {
        throw PW_ContractSupport.notImplemented('Hours.applyLedRosterActions');
    }

    /**
     * Staff add someone who showed up without signing up, matched to an existing Contact by email
     * or by name and phone, and checked in now.
     * @param request the walk-in's details
     * @return the person, their assignment, and whether they still need to sign a waiver
     */
    public PW_WalkInResultDto addWalkIn(PW_WalkInRequestDto request) {
        PW_HoursRosterChecks.checkWalkIn(request);
        PW_HoursRosterRules.requireRosterAccess();
        PW_Shift__c shift = findShift(selector.selectShift(request.shiftId), request.shiftId);
        if (PW_HoursRosterRules.daysFromToday(shift) != 0) {
            throw PW_Exception.validation(
                PW_HoursRosterRules.LABEL_NOT_TODAY,
                'Walk-ins are added on the day of the shift'
            );
        }
        return new PW_HoursRosterWalkIn(selector, shift.Id).add(request);
    }

    /**
     * Not built yet: comes with the shift lead tools.
     * @param identity the resolved portal identity
     * @param request the walk-in's details
     * @return never returns
     */
    public PW_WalkInResultDto addLedWalkIn(PW_Identity identity, PW_WalkInRequestDto request) {
        throw PW_ContractSupport.notImplemented('Hours.addLedWalkIn');
    }

    /**
     * Staff close out a shift on or after its day: who came, who left early, and no-shows. Hours
     * are recorded, the shift is Completed, and the people who came get a thank-you email.
     * @param request the Close out wizard's answers
     * @return what closing out did
     */
    public PW_CloseOutResultDto closeOutShift(PW_CloseOutRequestDto request) {
        PW_HoursRosterChecks.checkCloseOut(request);
        PW_HoursRosterRules.requireRosterAccess();
        PW_Shift__c shift = findShift(selector.selectShiftWithRoster(request.shiftId), request.shiftId);
        if (PW_HoursRosterRules.daysFromToday(shift) > 0) {
            throw PW_Exception.validation(
                PW_HoursRosterRules.LABEL_NOT_TODAY,
                'A shift is closed out on or after its day'
            );
        }
        return new PW_HoursRosterCloseOut(shift).run(request);
    }

    /**
     * Not built yet: comes with the shift lead tools.
     * @param identity the resolved portal identity
     * @param request the Close out wizard's answers
     * @return never returns
     */
    public PW_CloseOutResultDto closeOutLedShift(PW_Identity identity, PW_CloseOutRequestDto request) {
        throw PW_ContractSupport.notImplemented('Hours.closeOutLedShift');
    }

    /**
     * Not built yet: comes with QR self check-in.
     * @param identity the resolved portal identity
     * @param request the scanned code and location
     * @return never returns
     */
    public PW_RosterActionResultDto selfCheckIn(PW_Identity identity, PW_SelfCheckInRequestDto request) {
        throw PW_ContractSupport.notImplemented('Hours.selfCheckIn');
    }

    private static PW_Shift__c findShift(PW_Shift__c shift, Id shiftId) {
        if (shift == null) {
            throw new PW_Exception('No shift ' + shiftId).withLabelKey(PW_HoursRosterRules.LABEL_NOT_FOUND);
        }
        return shift;
    }
}
