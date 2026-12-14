/**
 * Record rules for `PW_Shift__c`: check-in codes.
 *
 * A check-in code is 12 characters from an alphabet with no look-alikes (no 0, O, 1, I, or L), drawn
 * with Crypto: 31^12, about 8 * 10^17 codes, so two shifts drawing the same one is practically
 * never. The trigger reads nothing, so it costs no query whatever saves the shifts. Codes in one
 * save are all different, and the Check-In Code field is Unique, so the database refuses a code
 * another shift already has (DUPLICATE_VALUE) rather than this class reading every shift to check.
 */
public inherited sharing class PW_ShiftDomain {
    /** The characters a check-in code is made of. */
    public static final String ALPHABET = '23456789ABCDEFGHJKMNPQRSTUVWXYZ';
    /** How long a check-in code is. */
    public static final Integer CODE_LENGTH = 12;
    // Codes a test needs drawn next, so it can make a clash happen.
    @TestVisible
    private static List<String> nextDraws = new List<String>();

    /**
     * Gives each shift with no check-in code a new one, different from every other code in the save.
     * Shifts with a code keep it.
     * @param shifts the shifts, before insert
     */
    public static void assignCheckInCodes(List<PW_Shift__c> shifts) {
        Set<String> used = new Set<String>();
        for (PW_Shift__c shift : shifts) {
            used.add(shift.PW_Check_In_Ref__c?.toUpperCase());
        }
        for (PW_Shift__c shift : shifts) {
            if (String.isBlank(shift.PW_Check_In_Ref__c)) {
                String code = drawCode();
                while (used.contains(code)) {
                    code = drawCode();
                }
                used.add(code);
                shift.PW_Check_In_Ref__c = code;
            }
        }
    }

    /**
     * Draws one random check-in code.
     * @return 12 characters from the alphabet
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
}
