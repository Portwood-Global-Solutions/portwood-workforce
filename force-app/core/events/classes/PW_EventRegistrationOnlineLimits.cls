/**
 * Rate limits on event bookings: public bookings per email and per internet address (Public Forms
 * per Hour), and signed-in bookings per person (Event Sign-Ups per Hour).
 */
public inherited sharing class PW_EventRegistrationOnlineLimits {
    private static final Integer HOUR = 3600;
    private static final Integer DEFAULT_FORMS_PER_HOUR = 30;
    private static final Integer DEFAULT_REGISTRATIONS_PER_HOUR = 10;

    /**
     * Counts a public booking, and refuses it past the limit for its email or its address.
     * @param normalizedEmail the booking's email, trimmed and lowercase
     */
    public static void countPublicBooking(String normalizedEmail) {
        Integer perHour = positiveOr(
            PW_EventRegistrationOnlineRules.settings()?.PW_Forms_Per_Hour__c,
            DEFAULT_FORMS_PER_HOUR
        );
        Map<String, Boolean> allowed = PW_RateLimiter.tryAcquire(
            new List<String>{ emailKey(normalizedEmail), addressKey() },
            perHour,
            HOUR
        );
        if (allowed.values().contains(false)) {
            throw PW_Exception.rateLimited('Too many public bookings from this email or address');
        }
    }

    /**
     * Counts a signed-in booking, and refuses it past the person's limit.
     * @param contactId the resolved identity's Contact
     */
    public static void countPersonBooking(Id contactId) {
        Integer perHour = positiveOr(
            PW_EventRegistrationOnlineRules.settings()?.PW_Registrations_Per_Hour__c,
            DEFAULT_REGISTRATIONS_PER_HOUR
        );
        PW_RateLimiter.check(personKey(contactId), perHour, HOUR);
    }

    /**
     * The rate limit key for public bookings from one email.
     * @param normalizedEmail the email, trimmed and lowercase
     * @return the key; PW_RateLimiter stores only its digest
     */
    public static String emailKey(String normalizedEmail) {
        return 'evt:register:email:' + normalizedEmail;
    }

    /**
     * The rate limit key for signed-in bookings by one person.
     * @param contactId the person's Contact
     * @return the key
     */
    public static String personKey(Id contactId) {
        return 'evt:register:contact:' + contactId;
    }

    private static String addressKey() {
        return 'evt:register:ip:' + PW_SourceNetwork.subject(null);
    }

    private static Integer positiveOr(Decimal configured, Integer fallback) {
        return configured == null || configured < 1 ? fallback : configured.intValue();
    }
}
