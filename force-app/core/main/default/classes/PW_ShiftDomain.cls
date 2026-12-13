/**
 * Record rules for `PW_Shift__c`: check-in codes.
 *
 * A check-in code is 8 characters from an alphabet with no look-alikes (no 0, O, 1, I, or L), drawn
 * with Crypto. Codes are drawn two per shift, checked against existing shifts in one query, and the
 * first unused ones are given out, so a clash is drawn again without a second query and the insert
 * never fails on the unique field. The check reads in system mode, because a code must be unique
 * across every shift, including ones the running user cannot see; it returns only which codes are
 * taken.
 */
public inherited sharing class PW_ShiftDomain {
    /** The characters a check-in code is made of. */
    public static final String ALPHABET = '23456789ABCDEFGHJKMNPQRSTUVWXYZ';
    /** How long a check-in code is. */
    public static final Integer CODE_LENGTH = 8;
    private static final Integer DRAWS_PER_SHIFT = 2;
    // Codes a test needs drawn next, so it can make a clash happen.
    @TestVisible
    private static List<String> nextDraws = new List<String>();

    /**
     * Gives each shift with no check-in code a new, unused one. Shifts with a code keep it.
     * @param shifts the shifts, before insert
     */
    public static void assignCheckInCodes(List<PW_Shift__c> shifts) {
        List<PW_Shift__c> missing = new List<PW_Shift__c>();
        for (PW_Shift__c shift : shifts) {
            if (String.isBlank(shift.PW_Check_In_Ref__c)) {
                missing.add(shift);
            }
        }
        if (missing.isEmpty()) {
            return;
        }
        Set<String> drawn = new Set<String>();
        while (drawn.size() < DRAWS_PER_SHIFT * missing.size()) {
            drawn.add(drawCode());
        }
        for (PW_Shift__c shift : shifts) {
            drawn.remove(shift.PW_Check_In_Ref__c?.toUpperCase());
        }
        drawn.removeAll(takenCodes(drawn));
        List<String> unused = new List<String>(drawn);
        if (unused.size() < missing.size()) {
            throw new PW_Exception('No unused check-in codes were drawn');
        }
        for (Integer i = 0; i < missing.size(); i++) {
            missing[i].PW_Check_In_Ref__c = unused[i];
        }
    }

    /**
     * Draws one random check-in code.
     * @return 8 characters from the alphabet
     */
    public static String drawCode() {
        if (!nextDraws.isEmpty()) {
            return nextDraws.remove(0);
        }
        List<String> characters = new List<String>();
        for (Integer i = 0; i < CODE_LENGTH; i++) {
            Integer index = Math.mod(
                Math.mod(Crypto.getRandomInteger(), ALPHABET.length()) + ALPHABET.length(),
                ALPHABET.length()
            );
            characters.add(ALPHABET.substring(index, index + 1));
        }
        return String.join(characters, '');
    }

    private static Set<String> takenCodes(Set<String> codes) {
        Set<String> taken = new Set<String>();
        for (PW_Shift__c shift : [
            SELECT PW_Check_In_Ref__c
            FROM PW_Shift__c
            WHERE PW_Check_In_Ref__c IN :codes
            WITH SYSTEM_MODE
        ]) {
            taken.add(shift.PW_Check_In_Ref__c.toUpperCase());
        }
        return taken;
    }
}
