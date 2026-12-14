/**
 * Who a portal request is acting as, returned by `PW_IdentityResolver.resolve`. Services read the
 * Contact, the kiosk device, and the scopes from here and never ask which identity mode the org
 * uses.
 *
 * A person's identity (magic link, lead, or portal user) holds a Contact. A kiosk identity holds
 * the kiosk device instead and acts for no person, so it can never reach an operation scoped to a
 * Contact: it holds only the kiosk scope, and reading `contactId` on it throws. Reading
 * `kioskDeviceId` on a person's identity throws the same way. Both fail closed as not authorized.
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

    private final Id person;
    private Id device;
    private final Set<String> granted;

    /**
     * The volunteer's Contact. A kiosk acts for no person: on a kiosk identity this throws.
     * @throws PW_Exception.NotAuthorizedException on a kiosk identity
     */
    public Id contactId {
        get {
            if (person == null) {
                throw PW_Exception.notAuthorized('A kiosk acts for no person');
            }
            return person;
        }
    }

    /**
     * The kiosk device the session was issued for. On any other identity this throws.
     * @throws PW_Exception.NotAuthorizedException on an identity with no kiosk device
     */
    public Id kioskDeviceId {
        get {
            if (device == null) {
                throw PW_Exception.notAuthorized('The identity is not a kiosk');
            }
            return device;
        }
    }

    /** How the volunteer signed in: one of the MODE constants. */
    public String mode { get; private set; }
    /** What the identity may do: SCOPE constants. A copy, so a caller cannot add a scope. */
    public Set<String> scopes {
        get {
            return granted.clone();
        }
    }
    /** The Portal Session behind the identity, or null in large org mode. */
    public Id sessionId { get; private set; }

    /**
     * Builds a person's identity. Only a kiosk identity may have no Contact, and a kiosk identity
     * never keeps one: for MODE_KIOSK the Contact given is dropped. Use `forKiosk` to bind a kiosk
     * identity to its device.
     * @param contactId the volunteer's Contact
     * @param mode one of the MODE constants
     * @param sessionId the Portal Session, or null
     * @throws PW_Exception.NotAuthorizedException when a person's identity has no Contact
     */
    public PW_Identity(Id contactId, String mode, Id sessionId) {
        if (contactId == null && mode != MODE_KIOSK) {
            throw PW_Exception.notAuthorized('An identity needs a Contact');
        }
        this.person = mode == MODE_KIOSK ? null : contactId;
        this.mode = mode;
        this.sessionId = sessionId;
        this.granted = scopesFor(mode);
    }

    /**
     * Builds a kiosk's identity: the kiosk scope only, bound to its device, with no Contact.
     * @param kioskDeviceId the Kiosk Device the session was issued for
     * @param sessionId the kiosk's Portal Session
     * @return the identity
     * @throws PW_Exception.NotAuthorizedException when there is no device
     */
    public static PW_Identity forKiosk(Id kioskDeviceId, Id sessionId) {
        if (kioskDeviceId == null) {
            throw PW_Exception.notAuthorized('A kiosk identity needs its device');
        }
        PW_Identity kiosk = new PW_Identity(null, MODE_KIOSK, sessionId);
        kiosk.device = kioskDeviceId;
        return kiosk;
    }

    /**
     * Says whether the identity is a kiosk, which acts for no person.
     * @return true for a kiosk identity
     */
    public Boolean isKiosk() {
        return mode == MODE_KIOSK;
    }

    /**
     * Says whether the identity holds a scope.
     * @param scope one of the SCOPE constants
     * @return true when held
     */
    public Boolean hasScope(String scope) {
        return granted.contains(scope);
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
