/**
 * How Intake decides that an applicant is a Contact already in the org, and which other Contacts
 * may be the same person. Works on records already read; it runs no query.
 *
 * Linking: the oldest Contact with the same email, else (paper applications only) the oldest with
 * the same first name, last name, and phone; the public form links by email only (A41). Possible duplicates: every other Contact with the same email, phone, or full
 * name, scored email 60, phone 30, name 20 (at most 100), highest first. matchReason is the
 * strongest reason as a key the screens translate: email, phone, or name. Phones compare by their
 * digits, so 555-0100 and (555) 0100 are the same.
 */
public inherited sharing class PW_IntakeApplicationsMatches {
    /** Reason key: the same email. */
    public static final String REASON_EMAIL = 'email';
    /** Reason key: the same phone. */
    public static final String REASON_PHONE = 'phone';
    /** Reason key: the same first and last name. */
    public static final String REASON_NAME = 'name';
    /** The most possible duplicates one applicant lists. */
    public static final Integer MAX_DUPLICATES = 10;
    private static final Integer EMAIL_SCORE = 60;
    private static final Integer PHONE_SCORE = 30;
    private static final Integer NAME_SCORE = 20;
    private static final Integer MIN_PHONE_DIGITS = 7;

    /**
     * The existing Contact an applicant is, if any.
     * @param applicant the applicant's name, email, and phone
     * @param candidates Contacts read for the applicant, oldest first
     * @return the Contact with the same email, else the same name and phone, else null
     */
    public static Contact existingFor(Contact applicant, List<Contact> candidates) {
        Contact byNameAndPhone = null;
        for (Contact candidate : candidates) {
            if (same(applicant.Email, candidate.Email)) {
                return candidate;
            }
            if (
                byNameAndPhone == null &&
                sameName(applicant, candidate) &&
                samePhone(applicant.Phone, candidate.Phone)
            ) {
                byNameAndPhone = candidate;
            }
        }
        return byNameAndPhone;
    }

    /**
     * The existing Contact with the applicant's email, if any; the public form links by email only
     * (A41), and the same name and phone only flag a possible duplicate.
     * @param applicant the applicant's name, email, and phone
     * @param candidates Contacts read for the applicant, the email match first
     * @return the oldest Contact with the same email, else null
     */
    public static Contact existingByEmail(Contact applicant, List<Contact> candidates) {
        for (Contact candidate : candidates) {
            if (same(applicant.Email, candidate.Email)) {
                return candidate;
            }
        }
        return null;
    }

    /**
     * True when the Contact was linked because its email matched (A22: Matched an Existing Person).
     * @param applicant the applicant
     * @param existing the linked Contact, or null
     * @return whether the emails are the same
     */
    public static Boolean matchedByEmail(Contact applicant, Contact existing) {
        return existing != null && same(applicant.Email, existing.Email);
    }

    /**
     * Other Contacts that may be the same person, highest score first.
     * @param applicant the applicant; a candidate with the applicant's Id is left out
     * @param candidates Contacts read for the applicant
     * @return at most MAX_DUPLICATES candidates
     */
    public static List<PW_DuplicateCandidateDto> duplicatesOf(Contact applicant, List<Contact> candidates) {
        List<Scored> scored = new List<Scored>();
        for (Contact candidate : candidates) {
            Scored match = new Scored(applicant, candidate);
            if (candidate.Id != applicant.Id && match.score > 0) {
                scored.add(match);
            }
        }
        scored.sort();
        List<PW_DuplicateCandidateDto> duplicates = new List<PW_DuplicateCandidateDto>();
        for (Integer i = 0; i < Math.min(scored.size(), MAX_DUPLICATES); i++) {
            duplicates.add(scored[i].toDto());
        }
        return duplicates;
    }

    /**
     * The digits of a phone number.
     * @param phone the phone as typed
     * @return its digits, or an empty string
     */
    public static String digits(String phone) {
        return phone == null ? '' : phone.replaceAll('[^0-9]', '');
    }

    private static Boolean same(String left, String right) {
        return String.isNotBlank(left) && String.isNotBlank(right) && left.trim().equalsIgnoreCase(right.trim());
    }

    private static Boolean sameName(Contact left, Contact right) {
        return same(left.FirstName, right.FirstName) && same(left.LastName, right.LastName);
    }

    private static Boolean samePhone(String left, String right) {
        String leftDigits = digits(left);
        return leftDigits.length() >= MIN_PHONE_DIGITS && leftDigits == digits(right);
    }

    private class Scored implements Comparable {
        private final Contact candidate;
        private Integer score = 0;
        private String reason;

        Scored(Contact applicant, Contact candidate) {
            this.candidate = candidate;
            add(same(applicant.Email, candidate.Email), EMAIL_SCORE, REASON_EMAIL);
            add(samePhone(applicant.Phone, candidate.Phone), PHONE_SCORE, REASON_PHONE);
            add(sameName(applicant, candidate), NAME_SCORE, REASON_NAME);
        }

        private void add(Boolean matches, Integer points, String why) {
            if (matches) {
                score += points;
                reason = reason == null ? why : reason;
            }
        }

        /**
         * Orders higher scores first.
         * @param other another scored candidate
         * @return negative when this one scores higher
         */
        public Integer compareTo(Object other) {
            return ((Scored) other).score - score;
        }

        PW_DuplicateCandidateDto toDto() {
            PW_DuplicateCandidateDto dto = new PW_DuplicateCandidateDto();
            dto.contactId = candidate.Id;
            dto.name = candidate.Name;
            dto.email = candidate.Email;
            dto.matchReason = reason;
            dto.score = score;
            return dto;
        }
    }
}
