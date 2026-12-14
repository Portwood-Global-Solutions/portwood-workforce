/**
 * Coverage reads and saves in system mode: every save, the reads of a shift lead's cover request
 * from the portal, and the reads of the wave and auto-fill jobs (system callers, which run as
 * whoever scheduled them and must see every open request and shift).
 *
 * Why system mode and without sharing: a lead's request runs as the portal guest user, which holds
 * no object permissions and no sharing by design (guest-safe endpoint standards). Only
 * PW_SwapsCoverageService uses this class, after PW_IdentityResolver has resolved a lead session,
 * and only for a shift whose Lead Volunteer (PW_Lead_Contact__c) is that identity's Contact: the
 * service refuses every other shift before it reads the pool or saves anything. Nothing here goes
 * back to a client: the service answers a CoverageView with no names in it. Staff requests are
 * saved here too, because Waves Sent and Last Wave At are system-managed fields, and only after
 * the service has checked create access and read the shift in user mode.
 */
public without sharing class PW_SwapsCoverageSystem extends PW_SwapsCoverageSelector {
    /**
     * How the work runs: system mode.
     * @return AccessLevel.SYSTEM_MODE
     */
    protected override AccessLevel mode() {
        return AccessLevel.SYSTEM_MODE;
    }

    // Apex applies the sharing of the class whose code runs, so each read is called from here to run
    // without sharing; the selector's own code is inherited sharing.

    /**
     * A shift, in system mode and without sharing.
     * @param shiftId the shift
     * @return the shift, or null when it does not exist
     */
    public override PW_Shift__c selectShift(Id shiftId) {
        return super.selectShift(shiftId);
    }

    /**
     * Active volunteers not on the shift, in system mode and without sharing.
     * @param shift the shift, with its Lead Volunteer
     * @return at most MAX_POOL Contact Ids
     */
    public override List<Id> selectPool(PW_Shift__c shift) {
        return super.selectPool(shift);
    }

    /**
     * Saves a coverage request in system mode. Waves Sent and Last Wave At are system-managed, so
     * staff cannot write them: PW_SwapsCoverageService checks that staff may create Coverage
     * Requests (a describe check) and reads the shift in user mode before it saves here.
     * @param request the request
     */
    public void insertRequest(PW_Coverage_Request__c request) {
        Database.insert(request, true, AccessLevel.SYSTEM_MODE);
    }

    /**
     * Due coverage requests, in system mode and without sharing (the wave job and sendCoverageWaves).
     * @param cutoff a request whose last wave went out after this still waits
     * @param onlyIds limit to these requests, or null for any
     * @param maxRows the most to answer
     * @return the due requests
     */
    public override List<PW_Coverage_Request__c> selectDueRequests(Datetime cutoff, Set<Id> onlyIds, Integer maxRows) {
        return super.selectDueRequests(cutoff, onlyIds, maxRows);
    }

    /**
     * Open shifts in a window, in system mode and without sharing (the auto-fill job and runAutoFill).
     * @param window the window's start, then its end
     * @param onlyIds limit to these shifts, or null for any
     * @param maxRows the most to answer
     * @return the shifts
     */
    public override List<PW_Shift__c> selectOpenShifts(List<Datetime> window, Set<Id> onlyIds, Integer maxRows) {
        return super.selectOpenShifts(window, onlyIds, maxRows);
    }

    /**
     * Bookings on the shifts, in system mode and without sharing.
     * @param shiftIds the shifts
     * @return the bookings
     */
    public override List<PW_Assignment__c> selectShiftBookings(Set<Id> shiftIds) {
        return super.selectShiftBookings(shiftIds);
    }

    /**
     * Earlier emails about the records, in system mode and without sharing.
     * @param relatedIds the records
     * @param templateKey the template
     * @return the logged Messages
     */
    public override List<PW_Message__c> selectAsked(Set<String> relatedIds, String templateKey) {
        return super.selectAsked(relatedIds, templateKey);
    }

    /**
     * Active volunteers, in system mode and without sharing.
     * @param maxRows the most to answer
     * @return their Contact Ids
     */
    public override List<Id> selectActivePool(Integer maxRows) {
        return super.selectActivePool(maxRows);
    }

    /**
     * Saves the waves sent and closed requests in system mode: Waves Sent, Last Wave At, Status, and
     * Filled By are system-managed, and only the wave job and sendCoverageWaves change them.
     * @param requests the requests, with only the changed fields set
     */
    public void updateRequests(List<PW_Coverage_Request__c> requests) {
        Database.update(requests, true, AccessLevel.SYSTEM_MODE);
    }
}
