/**
 * The Coverage part of Swaps: staff and shift leads flag a gap on a shift, and the first wave of
 * "Cover needed" emails (PW_Cover_Needed) goes to the best-fit eligible volunteers. Staff work runs
 * in user mode through PW_SwapsCoverageSelector; a lead's request from the portal runs through
 * PW_SwapsCoverageSystem, only for a shift the lead leads.
 */
public with sharing class PW_SwapsCoverageService implements PW_ISwapsCoverageService {
    private static final Set<String> KNOWN_STATUSES = new Set<String>{ 'Open', 'Filled', 'Cancelled', 'Expired' };

    /**
     * Staff flag a gap; the first wave goes to the best-fit eligible volunteers.
     * @param request the shift, how many people it needs, and why
     * @return the new coverage request
     */
    public PW_CoverageViewDto requestCoverage(PW_CoverageRequestInputDto request) {
        PW_SwapsCoverageRules.check(request);
        if (!Schema.SObjectType.PW_Coverage_Request__c.isCreateable()) {
            throw PW_Exception.notAuthorized('Cannot create Coverage Requests');
        }
        PW_SwapsCoverageSelector store = new PW_SwapsCoverageSelector();
        PW_Shift__c shift = store.selectShift(request.shiftId);
        if (shift == null) {
            throw PW_Exception.validation('PW_Error_Not_Found', 'No shift ' + request.shiftId);
        }
        return open(store, shift, draft(request, null));
    }

    /**
     * A shift lead flags a gap on a shift they lead.
     * @param identity the signed-in lead
     * @param request the shift, how many people it needs, and why
     * @return the new coverage request
     */
    public PW_CoverageViewDto requestLedCoverage(PW_Identity identity, PW_CoverageRequestInputDto request) {
        if (identity?.contactId == null || !identity.hasScope(PW_Identity.SCOPE_LEAD)) {
            throw PW_Exception.notAuthorized('A signed-in lead is needed');
        }
        PW_SwapsCoverageRules.check(request);
        PW_SwapsCoverageSelector store = new PW_SwapsCoverageSystem();
        PW_Shift__c shift = store.selectShift(request.shiftId);
        if (shift == null || shift.PW_Lead_Contact__c != identity.contactId) {
            throw PW_Exception.validation('PW_Error_Hrs_Not_Your_Shift', 'Not a shift this lead leads');
        }
        return open(store, shift, draft(request, identity.contactId));
    }

    /**
     * Coverage requests and their waves.
     * @param filter the statuses (all when blank) and an optional date range of shift starts
     * @return at most 200 requests, soonest shift first
     */
    public List<PW_CoverageViewDto> listCoverage(PW_CoverageFilterDto filter) {
        List<String> statuses = filter?.statuses == null || filter.statuses.isEmpty()
            ? new List<String>(KNOWN_STATUSES)
            : filter.statuses;
        if (!KNOWN_STATUSES.containsAll(statuses)) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'Unknown status');
        }
        List<Datetime> window = PW_SwapsCoverageRules.window(filter?.range);
        List<PW_CoverageViewDto> views = new List<PW_CoverageViewDto>();
        for (
            PW_Coverage_Request__c row : new PW_SwapsCoverageSelector().selectCoverage(statuses, window[0], window[1])
        ) {
            views.add(view(row, row.PW_Shift__r));
        }
        return views;
    }

    /**
     * Not built yet: waits on a decision about its batch budget (see the SWP-002 report).
     * @param asOf the time to judge waits from
     * @return never returns; throws PW_Error_Not_Implemented
     */
    public Integer sendCoverageWaves(Datetime asOf) {
        throw PW_ContractSupport.notImplemented('Swaps.sendCoverageWaves');
    }

    /**
     * Not built yet: waits on a decision about its batch budget (see the SWP-002 report).
     * @param windowHours how far ahead to look
     * @return never returns; throws PW_Error_Not_Implemented
     */
    public Integer runAutoFill(Integer windowHours) {
        throw PW_ContractSupport.notImplemented('Swaps.runAutoFill');
    }

    private static PW_Coverage_Request__c draft(PW_CoverageRequestInputDto input, Id leadId) {
        return new PW_Coverage_Request__c(
            PW_Shift__c = input.shiftId,
            PW_Status__c = 'Open',
            PW_Spots_Needed__c = input.spotsNeeded,
            PW_Reason__c = input.reason?.abbreviate(255),
            PW_Waves_Sent__c = 1,
            PW_Last_Wave_At__c = Datetime.now(),
            PW_Requested_By__c = leadId
        );
    }

    private static PW_CoverageViewDto open(
        PW_SwapsCoverageSelector store,
        PW_Shift__c shift,
        PW_Coverage_Request__c request
    ) {
        List<Id> pool = store.selectPool(shift);
        new PW_SwapsCoverageSystem().insertRequest(request);
        PW_SwapsCoverageWaves.send(shift, request.Id, pool);
        return view(request, shift);
    }

    private static PW_CoverageViewDto view(PW_Coverage_Request__c request, PW_Shift__c shift) {
        PW_CoverageViewDto answer = new PW_CoverageViewDto();
        answer.coverageId = request.Id;
        answer.shiftId = shift.Id;
        answer.shiftName = shift.Name;
        answer.startsAt = shift.PW_Start__c;
        answer.spotsNeeded = request.PW_Spots_Needed__c?.intValue();
        answer.wavesSent = request.PW_Waves_Sent__c == null ? 0 : request.PW_Waves_Sent__c.intValue();
        answer.status = request.PW_Status__c;
        answer.spotsFilled = PW_SwapsCoverageRules.spotsFilled(request, shift);
        return answer;
    }
}
