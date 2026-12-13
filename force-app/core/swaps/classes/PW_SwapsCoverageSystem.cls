/**
 * Coverage reads and saves in system mode, for a shift lead's cover request from the portal.
 *
 * Why system mode and without sharing: a lead's request runs as the portal guest user, which holds
 * no object permissions and no sharing by design (guest-safe endpoint standards). Only
 * PW_SwapsCoverageService uses this class, after PW_IdentityResolver has resolved a lead session,
 * and only for a shift whose Lead Volunteer (PW_Lead_Contact__c) is that identity's Contact: the
 * service refuses every other shift before it reads the pool or saves anything. Nothing here goes
 * back to a client: the service answers a CoverageView with no names in it.
 */
public without sharing class PW_SwapsCoverageSystem extends PW_SwapsCoverageSelector {
    /**
     * How the work runs: system mode.
     * @return AccessLevel.SYSTEM_MODE
     */
    protected override AccessLevel mode() {
        return AccessLevel.SYSTEM_MODE;
    }

    /**
     * Saves a lead's coverage request in system mode.
     * @param request the request, on a shift the lead leads
     */
    public override void insertRequest(PW_Coverage_Request__c request) {
        Database.insert(request, true, AccessLevel.SYSTEM_MODE);
    }
}
