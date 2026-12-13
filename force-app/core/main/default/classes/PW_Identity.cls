/**
 * Who a portal request is acting as, returned by `PW_IdentityResolver.resolve`. Services read the
 * Contact and scopes from here and never ask which identity mode the org uses.
 */
public inherited sharing class PW_Identity {
    /** Signed in with a magic link or code (small org mode). */
    public static final String MODE_MAGIC_LINK = 'Magic Link';
    /** A kiosk session issued for a device. */
    public static final String MODE_KIOSK = 'Kiosk';
    /** A shift lead session. */
    public static final String MODE_LEAD = 'Lead';
    /** Logged in as an Experience Cloud user (large org mode). */
    public static final String MODE_PORTAL_USER = 'Portal User';

    /** May act on the volunteer's own records. */
    public static final String SCOPE_SELF = 'self';
    /** May use kiosk pages. */
    public static final String SCOPE_KIOSK = 'kiosk';
    /** May use shift lead pages for shifts the volunteer leads. */
    public static final String SCOPE_LEAD = 'lead';

    /** The volunteer's Contact. Never null. */
    public Id contactId { get; private set; }
    /** How the volunteer signed in: one of the MODE constants. */
    public String mode { get; private set; }
    /** What the identity may do: SCOPE constants. */
    public Set<String> scopes { get; private set; }
    /** The Portal Session behind the identity, or null in large org mode. */
    public Id sessionId { get; private set; }

    /**
     * Builds an identity.
     * @param contactId the volunteer's Contact
     * @param mode one of the MODE constants
     * @param sessionId the Portal Session, or null
     */
    public PW_Identity(Id contactId, String mode, Id sessionId) {
        if (contactId == null) {
            throw PW_Exception.notAuthorized('An identity needs a Contact');
        }
        this.contactId = contactId;
        this.mode = mode;
        this.sessionId = sessionId;
        this.scopes = scopesFor(mode);
    }

    /**
     * Says whether the identity holds a scope.
     * @param scope one of the SCOPE constants
     * @return true when held
     */
    public Boolean hasScope(String scope) {
        return scopes.contains(scope);
    }

    private static Set<String> scopesFor(String mode) {
        if (mode == MODE_KIOSK) {
            return new Set<String>{ SCOPE_KIOSK };
        }
        if (mode == MODE_LEAD) {
            return new Set<String>{ SCOPE_SELF, SCOPE_LEAD };
        }
        return new Set<String>{ SCOPE_SELF };
    }
}
