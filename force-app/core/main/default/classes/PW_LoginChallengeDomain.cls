/**
 * Record rules for `PW_Login_Challenge__c`: issuing a challenge with a fresh link value and code,
 * matching a link or code against stored digests in constant time, and counting wrong codes until
 * a challenge locks. `PW_MagicLinkService` calls these; nothing here reads or saves records.
 */
public inherited sharing class PW_LoginChallengeDomain {
    /**
     * Builds an unsaved challenge with a new random link value and code. Only their digests go on
     * the record; the raw values are returned once, for the email.
     * @param contactId the volunteer's Contact, or null when the address matched no one
     * @param emailDigest SHA-256 hex digest of the normalized address
     * @return the challenge and its raw link value and code
     */
    public static Issued issue(Id contactId, String emailDigest) {
        Issued result = new Issued();
        result.linkValue = PW_Digest.randomUrlValue();
        result.code = PW_Digest.randomDigits(PW_MagicLinkService.CODE_DIGITS);
        result.challenge = new PW_Login_Challenge__c(
            PW_Contact__c = contactId,
            PW_Email_Digest__c = emailDigest,
            PW_Code_Digest__c = codeDigest(emailDigest, result.code),
            PW_Link_Digest__c = PW_Digest.sha256Hex(result.linkValue),
            PW_Expires_At__c = Datetime.now().addMinutes(PW_MagicLinkService.CHALLENGE_MINUTES),
            PW_Attempts__c = 0,
            PW_Consumed__c = false
        );
        return result;
    }

    /**
     * The stored digest for a code: SHA-256 of the email digest and the code together, so the same
     * code for two addresses never digests the same way.
     * @param emailDigest SHA-256 hex digest of the normalized address
     * @param code the 6-digit code
     * @return the code digest
     */
    public static String codeDigest(String emailDigest, String code) {
        return PW_Digest.sha256Hex(emailDigest + ':' + code);
    }

    /**
     * Says whether a challenge has had too many wrong codes.
     * @param challenge the challenge
     * @return true when locked
     */
    public static Boolean isLocked(PW_Login_Challenge__c challenge) {
        return challenge.PW_Attempts__c != null && challenge.PW_Attempts__c >= PW_MagicLinkService.MAX_CODE_ATTEMPTS;
    }

    /**
     * Finds the unlocked challenge whose link digest matches, comparing in constant time.
     * @param challenges open challenges read by link digest
     * @param linkDigest the digest of the link value sent
     * @return the match, or null
     */
    public static PW_Login_Challenge__c matchLink(List<PW_Login_Challenge__c> challenges, String linkDigest) {
        PW_Login_Challenge__c match;
        for (PW_Login_Challenge__c challenge : unlocked(challenges)) {
            if (PW_Digest.constantTimeEquals(challenge.PW_Link_Digest__c, linkDigest)) {
                match = challenge;
            }
        }
        return match;
    }

    /**
     * Finds the unlocked challenge whose code digest matches, comparing in constant time.
     * @param challenges open challenges read by email digest
     * @param expectedDigest the code digest for the code sent
     * @return the match, or null
     */
    public static PW_Login_Challenge__c matchCode(List<PW_Login_Challenge__c> challenges, String expectedDigest) {
        PW_Login_Challenge__c match;
        for (PW_Login_Challenge__c challenge : unlocked(challenges)) {
            if (PW_Digest.constantTimeEquals(challenge.PW_Code_Digest__c, expectedDigest)) {
                match = challenge;
            }
        }
        return match;
    }

    /**
     * Counts a wrong code against every unlocked challenge and locks (consumes) any that reach the
     * limit.
     * @param challenges open challenges for the address
     * @return the challenges that changed and need saving
     */
    public static List<PW_Login_Challenge__c> countWrongCode(List<PW_Login_Challenge__c> challenges) {
        List<PW_Login_Challenge__c> changed = unlocked(challenges);
        for (PW_Login_Challenge__c challenge : changed) {
            challenge.PW_Attempts__c = (challenge.PW_Attempts__c == null ? 0 : challenge.PW_Attempts__c) + 1;
            challenge.PW_Consumed__c = isLocked(challenge);
        }
        return changed;
    }

    private static List<PW_Login_Challenge__c> unlocked(List<PW_Login_Challenge__c> challenges) {
        List<PW_Login_Challenge__c> result = new List<PW_Login_Challenge__c>();
        for (PW_Login_Challenge__c challenge : challenges) {
            if (!isLocked(challenge)) {
                result.add(challenge);
            }
        }
        return result;
    }

    /**
     * A new challenge and the raw values to email. The raw values are never stored.
     */
    public inherited sharing class Issued {
        /** The unsaved challenge, holding only digests. */
        public PW_Login_Challenge__c challenge { get; set; }
        /** The one-time link value. */
        public String linkValue { get; set; }
        /** The 6-digit code. */
        public String code { get; set; }
    }
}
