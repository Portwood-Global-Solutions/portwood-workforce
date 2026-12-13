/**
 * The ShiftGeneration system job. It records how far each shift pattern has made shifts.
 *
 * Why system mode and without sharing: Shifts Made Through (PW_Shift_Pattern__c.PW_Generated_Through__c)
 * is set only by Portwood code, so every permission set grants it read-only and a user-mode save
 * cannot write it. markGenerated writes that one field, and nothing else, on patterns its callers
 * have just saved in user mode or selected themselves. It never takes an Id from a request.
 */
public without sharing class PW_ShiftGenerationJob {
    /**
     * Records the last date each pattern has made shifts for.
     * @param madeThrough the last date, by pattern Id; the patterns were just saved or selected
     */
    public static void markGenerated(Map<Id, Date> madeThrough) {
        List<PW_Shift_Pattern__c> patterns = new List<PW_Shift_Pattern__c>();
        for (Id patternId : madeThrough.keySet()) {
            patterns.add(new PW_Shift_Pattern__c(Id = patternId, PW_Generated_Through__c = madeThrough.get(patternId)));
        }
        if (!patterns.isEmpty()) {
            Database.update(patterns, true, AccessLevel.SYSTEM_MODE);
        }
    }
}
