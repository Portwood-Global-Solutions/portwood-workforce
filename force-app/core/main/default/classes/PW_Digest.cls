/**
 * Digest and random-value helpers for portal sign-in. Raw sign-in values are never stored: only
 * their SHA-256 hex digests (or, for short codes, keyed HMAC-SHA256 digests) are, and digests are
 * compared in constant time.
 */
public inherited sharing class PW_Digest {
    private static final String DIGEST_ALGORITHM = 'SHA-256';
    private static final String MAC_ALGORITHM = 'hmacSHA256';
    private static final Integer RANDOM_BYTES = 32;
    private static final Long POSITIVE_MASK = 9223372036854775807L;

    /**
     * Returns the lowercase hex SHA-256 digest of a UTF-8 string.
     * @param value the value to digest; null is treated as an empty string
     * @return 64 lowercase hex characters
     */
    public static String sha256Hex(String value) {
        Blob digest = Crypto.generateDigest(DIGEST_ALGORITHM, Blob.valueOf(value == null ? '' : value));
        return EncodingUtil.convertToHex(digest);
    }

    /**
     * Returns the lowercase hex HMAC-SHA256 of a UTF-8 string under a key. Used for values that
     * have so few possibilities (such as an 8-digit code) that a plain digest could be reversed by
     * trying them all.
     * @param value the value to digest; null is treated as an empty string
     * @param key the secret key; must not be blank
     * @return 64 lowercase hex characters
     */
    public static String hmacSha256Hex(String value, String key) {
        if (String.isBlank(key)) {
            throw new PW_Exception('An HMAC needs a key');
        }
        Blob mac = Crypto.generateMac(MAC_ALGORITHM, Blob.valueOf(value == null ? '' : value), Blob.valueOf(key));
        return EncodingUtil.convertToHex(mac);
    }

    /**
     * Returns 32 cryptographically random bytes as 64 lowercase hex characters.
     * @return the random value
     */
    public static String randomHex() {
        return EncodingUtil.convertToHex(Crypto.generateAesKey(RANDOM_BYTES * 8));
    }

    /**
     * Compares two strings in time that depends only on their lengths, so a caller cannot learn
     * how many leading characters matched.
     * @param left first value
     * @param right second value
     * @return true when both are non-null and equal, character for character
     */
    public static Boolean constantTimeEquals(String left, String right) {
        if (left == null || right == null) {
            return false;
        }
        List<Integer> leftChars = left.getChars();
        List<Integer> rightChars = right.getChars();
        Integer difference = leftChars.size() ^ rightChars.size();
        Integer length = Math.max(leftChars.size(), rightChars.size());
        for (Integer i = 0; i < length; i++) {
            Integer leftChar = i < leftChars.size() ? leftChars[i] : 0;
            Integer rightChar = i < rightChars.size() ? rightChars[i] : 0;
            difference |= leftChar ^ rightChar;
        }
        return difference == 0;
    }

    /**
     * Returns 32 cryptographically random bytes as unpadded base64url text (43 characters), safe to
     * put in a URL fragment.
     * @return the random value
     */
    public static String randomUrlValue() {
        Blob bytes = Crypto.generateAesKey(RANDOM_BYTES * 8);
        return EncodingUtil.base64Encode(bytes).replace('+', '-').replace('/', '_').replace('=', '');
    }

    /**
     * Returns a uniformly random string of decimal digits, using rejection sampling so no digit is
     * more likely than another.
     * @param count how many digits, from 1 to 18
     * @return the digits, with leading zeros kept
     */
    public static String randomDigits(Integer count) {
        if (count == null || count < 1 || count > 18) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'Digit count must be 1 to 18');
        }
        Long range = 1;
        for (Integer i = 0; i < count; i++) {
            range *= 10;
        }
        Long ceiling = POSITIVE_MASK - Math.mod(POSITIVE_MASK, range);
        Long candidate = Crypto.getRandomLong() & POSITIVE_MASK;
        while (candidate >= ceiling) {
            candidate = Crypto.getRandomLong() & POSITIVE_MASK;
        }
        return String.valueOf(Math.mod(candidate, range)).leftPad(count, '0');
    }

    /**
     * Returns true when the value is unpadded base64url text of the length `randomUrlValue` makes.
     * @param value the value to check
     * @return true when the format is right
     */
    public static Boolean isUrlValue(String value) {
        return value != null && value.length() == 43 && Pattern.matches('[A-Za-z0-9_-]{43}', value);
    }

    /**
     * Lowercases and trims an email address so equal addresses digest the same way.
     * @param email the address as typed
     * @return the normalized address, or an empty string for null
     */
    public static String normalizeEmail(String email) {
        return email == null ? '' : email.trim().toLowerCase();
    }
}
