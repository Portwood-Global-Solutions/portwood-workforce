/**
 * The portal's public read of open shifts.
 *
 * Why system mode and without sharing: ShiftGeneration.listOpenShifts is a published-content read
 * that anyone may call, signed in or not, and the portal guest user holds no object permissions
 * and no sharing (by design, see the guest-safe endpoint standards). Only
 * PW_ShiftGenerationOpeningsService calls this class. It runs the selector's one fixed query, which
 * keeps only open shifts whose visibility resolves to Public in Active programs, and reads only the
 * fields OpenShiftView needs: never a Contact, an Assignment, or a shift lead. The service turns
 * the rows into allow-listed DTOs, so no record leaves the server.
 */
public without sharing class PW_ShiftGenerationOpeningsSystem {
    /**
     * Reads the open, public shifts a filter asks for.
     * @param filter the window, programs, and chapters
     * @return at most PW_ShiftGenerationOpeningsSelector.MAX_ROWS shifts, soonest first
     */
    public List<PW_Shift__c> selectOpenPublic(PW_ShiftGenerationOpeningsSelector.Filter filter) {
        return (List<PW_Shift__c>) Database.queryWithBinds(
            PW_ShiftGenerationOpeningsSelector.openShiftQuery(filter),
            PW_ShiftGenerationOpeningsSelector.openShiftBinds(filter),
            AccessLevel.SYSTEM_MODE
        );
    }
}
