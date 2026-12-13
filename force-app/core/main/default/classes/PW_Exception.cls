/**
 * Base exception for Portwood Volunteers. Every Portwood exception carries a custom label key so a
 * controller can show a plain-language message from the label instead of the technical message.
 * Throw a subtype through the factory methods, for example
 * `throw PW_Exception.notAuthorized('No session for this request');`.
 */
public virtual inherited sharing class PW_Exception extends Exception {
    /** Label key used when a subtype does not set one. */
    public static final String LABEL_UNEXPECTED = 'PW_Error_Unexpected';
    /** Label key for a request that has no valid identity or permission. */
    public static final String LABEL_NOT_AUTHORIZED = 'PW_Error_Not_Authorized';
    /** Label key for input that fails validation. */
    public static final String LABEL_VALIDATION = 'PW_Error_Validation';
    /** Label key for a request refused by a rate limit. */
    public static final String LABEL_RATE_LIMITED = 'PW_Error_Rate_Limited';

    private String labelKey;

    /**
     * Returns the custom label key that names the plain-language message for this error.
     * @return the label key, never blank
     */
    public String getLabelKey() {
        return String.isBlank(labelKey) ? defaultLabelKey() : labelKey;
    }

    /**
     * Sets the custom label key and returns this exception so it can be thrown in one line.
     * @param key custom label API name, for example `PW_Error_Shift_Full`
     * @return this exception
     */
    public PW_Exception withLabelKey(String key) {
        this.labelKey = key;
        return this;
    }

    /**
     * Returns the plain-language message for the running user's language. Falls back to the
     * unexpected-error label when a label is missing.
     * @return the user-facing message
     */
    public String getUserMessage() {
        return PW_Exception.labelText(getLabelKey());
    }

    /**
     * Label key used when none was set. Subtypes override this.
     * @return the default label key
     */
    protected virtual String defaultLabelKey() {
        return LABEL_UNEXPECTED;
    }

    /**
     * Builds a NotAuthorizedException with the default label key.
     * @param detail technical detail for logs; never shown to the user
     * @return the exception to throw
     */
    public static NotAuthorizedException notAuthorized(String detail) {
        return new NotAuthorizedException(detail);
    }

    /**
     * Builds a ValidationException with the given label key.
     * @param key custom label API name that explains what to fix
     * @param detail technical detail for logs
     * @return the exception to throw
     */
    public static ValidationException validation(String key, String detail) {
        ValidationException error = new ValidationException(detail);
        error.withLabelKey(key);
        return error;
    }

    /**
     * Builds a RateLimitedException with the default label key.
     * @param detail technical detail for logs
     * @return the exception to throw
     */
    public static RateLimitedException rateLimited(String detail) {
        return new RateLimitedException(detail);
    }

    /**
     * Resolves a custom label to text in the running user's language, with safe fallbacks.
     * @param key custom label API name
     * @return the label text, else the unexpected-error label text, else that label's key
     */
    public static String labelText(String key) {
        String text = labelOrNull(key);
        if (text == null) {
            text = labelOrNull(LABEL_UNEXPECTED);
        }
        return text == null ? LABEL_UNEXPECTED : text;
    }

    /**
     * Reads a custom label in the running user's language.
     * @param key custom label API name
     * @return the label text, or null when the label does not exist
     */
    public static String labelOrNull(String key) {
        if (String.isBlank(key)) {
            return null;
        }
        try {
            return System.Label.get('', key, UserInfo.getLanguage());
        } catch (System.InvalidParameterValueException error) {
            return null;
        }
    }

    /**
     * The request has no valid portal identity, or the identity may not act on the record.
     */
    public virtual inherited sharing class NotAuthorizedException extends PW_Exception {
        /**
         * Label key for not-authorized errors.
         * @return the label key
         */
        protected override String defaultLabelKey() {
            return LABEL_NOT_AUTHORIZED;
        }
    }

    /**
     * The input fails validation; the label key says what to fix.
     */
    public virtual inherited sharing class ValidationException extends PW_Exception {
        /**
         * Label key for validation errors.
         * @return the label key
         */
        protected override String defaultLabelKey() {
            return LABEL_VALIDATION;
        }
    }

    /**
     * The request was refused because a rate limit was reached.
     */
    public virtual inherited sharing class RateLimitedException extends PW_Exception {
        /**
         * Label key for rate-limit errors.
         * @return the label key
         */
        protected override String defaultLabelKey() {
            return LABEL_RATE_LIMITED;
        }
    }
}
