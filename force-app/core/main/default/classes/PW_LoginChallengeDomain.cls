/**
 * Record rules for `PW_Login_Challenge__c`: issuing a challenge with a fresh link value and code,
 * retiring older challenges, picking the one challenge a code is checked against, matching a link
 * or code against stored digests in constant time, and counting wrong codes until a challenge
 * locks. `PW_MagicLinkService` calls these; nothing here reads or saves challenges (the code digest
 * reads the org's sign-in pepper through `PW_IdentitySystem`).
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
            PW_Otp_Digest__c = codeDigest(emailDigest, result.code),
            PW_Link_Digest__c = PW_Digest.sha256Hex(result.linkValue),
            PW_Expires_At__c = Datetime.now().addMinutes(PW_MagicLinkService.CHALLENGE_MINUTES),
            PW_Attempts__c = 0,
            PW_Consumed__c = false
        );
        return result;
    }

    /**
     * The stored digest for a code: HMAC-SHA256 of the email digest and the code together, keyed
     * with the org's sign-in pepper. The email digest means the same code for two addresses never
     * digests the same way; the pepper means someone who copies a digest out of the org cannot try
     * all hundred million codes against it offline (red team RT-04).
     * @param emailDigest SHA-256 hex digest of the normalized address
     * @param code the 8-digit code
     * @return the code digest
     */
    public static String codeDigest(String emailDigest, String code) {
        return PW_Digest.hmacSha256Hex(emailDigest + ':' + code, PW_IdentitySystem.pepper());
    }

    /**
     * A code as an email shows it: two groups of 4 digits with a space between, easier to read and
     * type than 8 in a row. The sign-in page takes the code with or without the space.
     * @param code the 8-digit code
     * @return the code in two groups, or the value unchanged when it is not 8 digits
     */
    public static String readableCode(String code) {
        Integer half = PW_MagicLinkService.CODE_DIGITS / 2;
        if (code == null || code.length() != PW_MagicLinkService.CODE_DIGITS) {
            return code;
        }
        return code.left(half) + ' ' + code.substring(half);
    }

    /**
     * Closes challenges so they can never be used, for example the older challenges for an address
     * when a new one is issued: only the newest code and link may work (red team RT-01).
     * @param challenges open challenges
     * @return the same challenges, now consumed, to save
     */
    public static List<PW_Login_Challenge__c> retire(List<PW_Login_Challenge__c> challenges) {
        for (PW_Login_Challenge__c challenge : challenges) {
            challenge.PW_Consumed__c = true;
        }
        return challenges;
    }

    /**
     * The one challenge a code is checked against: the newest unlocked one. A code is never checked
     * against every open challenge, because each extra live code would multiply a guess's chance.
     * @param challenges open challenges for one address, with CreatedDate and Name
     * @return the newest unlocked challenge, or null
     */
    public static PW_Login_Challenge__c newest(List<PW_Login_Challenge__c> challenges) {
        PW_Login_Challenge__c result;
        for (PW_Login_Challenge__c challenge : unlocked(challenges)) {
            if (result == null || isNewer(challenge, result)) {
                result = challenge;
            }
        }
        return result;
    }

    /**
     * Says whether a challenge still belongs to its Contact's current email address. A challenge
     * opened for an address the Contact no longer has must not sign in (red team RT-02).
     * @param challenge an open challenge read with PW_Contact__r.Email
     * @return true when the challenge has a Contact whose address digests to the challenge's
     */
    public static Boolean matchesContactEmail(PW_Login_Challenge__c challenge) {
        if (challenge == null || challenge.PW_Contact__c == null || challenge.PW_Contact__r == null) {
            return false;
        }
        String current = PW_Digest.sha256Hex(PW_Digest.normalizeEmail(challenge.PW_Contact__r.Email));
        return String.isNotBlank(challenge.PW_Contact__r.Email) &&
            PW_Digest.constantTimeEquals(current, challenge.PW_Email_Digest__c);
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
            if (PW_Digest.constantTimeEquals(challenge.PW_Otp_Digest__c, expectedDigest)) {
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

    // Newer by creation time; within the same second, by the auto-number name, which only grows.
    private static Boolean isNewer(PW_Login_Challenge__c candidate, PW_Login_Challenge__c current) {
        if (candidate.CreatedDate != current.CreatedDate) {
            return candidate.CreatedDate > current.CreatedDate;
        }
        String candidateName = candidate.Name == null ? '' : candidate.Name;
        String currentName = current.Name == null ? '' : current.Name;
        if (candidateName.length() != currentName.length()) {
            return candidateName.length() > currentName.length();
        }
        return candidateName.compareTo(currentName) > 0;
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
        /** The 8-digit code. */
        public String code { get; set; }
    }
}
