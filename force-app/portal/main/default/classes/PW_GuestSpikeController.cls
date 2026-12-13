/**
 * SPIKE ONLY (Movement 0 React guest spike, see docs/decisions/0001-portal-framework.md).
 * Remove before the portal ships; the real endpoints are PW_Guest*Controller classes that
 * resolve the volunteer through PW_IdentityResolver.
 *
 * Why "without sharing": this class serves the guest user of the PW_Volunteer_Portal site.
 * Secure guest rules make every object Private to guests, and the PW_Guest permission set
 * grants no object permissions, so the guest can never read these records directly. The
 * class therefore reads in system mode and returns only allow-listed fields: published
 * opportunities, or the one Contact behind a valid session key.
 *
 * Why Apex REST and not @AuraEnabled: a React UI bundle reaches Apex only through the
 * site's API proxy (/services/apexrest), so guest endpoints for React must be REST resources.
 *
 * GET  /services/apexrest/pw/spike/opportunities  -> listPublishedOpportunities()
 * POST /services/apexrest/pw/spike/whoami {"token"} -> whoAmI(token)
 */
@RestResource(urlMapping='/pw/spike/*')
global without sharing class PW_GuestSpikeController {
    private static final Integer MAX_ROWS = 50;
    private static final Integer MIN_KEY_LENGTH = 32;
    private static final Integer MAX_KEY_LENGTH = 128;
    private static final Pattern KEY_FORMAT = Pattern.compile('^[A-Za-z0-9_-]+$');

    /** One published opportunity, with an explicit field allow-list. */
    global class OpportunityDto {
        public String title;
        public Date startsOn;
        public String location;
    }

    /** Who the caller is. The shape is the same for every outcome, so nothing leaks. */
    global class IdentityDto {
        public Boolean signedIn = false;
        public String mode = 'none';
        public Id contactId;
        public String firstName;
    }

    /**
     * Public read: published opportunities only, allow-listed fields only. No token needed.
     * @return up to 50 published opportunities, soonest first
     */
    @HttpGet
    global static List<OpportunityDto> listPublishedOpportunities() {
        List<OpportunityDto> results = new List<OpportunityDto>();
        for (PW_Spike_Opportunity__c row : [
            SELECT Name, PW_Starts_On__c, PW_Location__c
            FROM PW_Spike_Opportunity__c
            WHERE PW_Published__c = TRUE
            WITH SYSTEM_MODE
            ORDER BY PW_Starts_On__c ASC NULLS LAST
            LIMIT :MAX_ROWS
        ]) {
            OpportunityDto dto = new OpportunityDto();
            dto.title = row.Name;
            dto.startsOn = row.PW_Starts_On__c;
            dto.location = row.PW_Location__c;
            results.add(dto);
        }
        return results;
    }

    /**
     * Resolves the caller. Small org mode: a valid, unexpired, unrevoked session key sent
     * in the POST body (never in the URL). Large org mode: a logged-in site user with a
     * Contact. Fails closed.
     * @param token the small org mode session key, or blank for a logged-in site user
     * @return who the caller is; signedIn is false (and the status 401) when unknown
     */
    @HttpPost
    global static IdentityDto whoAmI(String token) {
        IdentityDto identity = resolve(token);
        if (!identity.signedIn && RestContext.response != null) {
            RestContext.response.statusCode = 401;
        }
        return identity;
    }

    @TestVisible
    private static IdentityDto resolve(String key) {
        if (String.isNotBlank(key)) {
            return resolveSessionKey(key);
        }
        if (!Auth.CommunitiesUtil.isGuestUser()) {
            return resolveLoggedInUser();
        }
        return new IdentityDto();
    }

    private static IdentityDto resolveSessionKey(String key) {
        if (!isWellFormed(key)) {
            return new IdentityDto();
        }
        String digest = EncodingUtil.convertToHex(Crypto.generateDigest('SHA-256', Blob.valueOf(key)));
        List<PW_Spike_Session__c> sessions = [
            SELECT PW_Session_Digest__c, PW_Expires_At__c, PW_Revoked__c, PW_Contact__c, PW_Contact__r.FirstName
            FROM PW_Spike_Session__c
            WHERE PW_Session_Digest__c = :digest
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        if (sessions.isEmpty()) {
            return new IdentityDto();
        }
        PW_Spike_Session__c session = sessions[0];
        Boolean usable =
            constantTimeEquals(session.PW_Session_Digest__c, digest) &&
            !session.PW_Revoked__c &&
            session.PW_Contact__c != null &&
            session.PW_Expires_At__c != null &&
            session.PW_Expires_At__c > System.now();
        if (!usable) {
            return new IdentityDto();
        }
        return signedIn('small', session.PW_Contact__c, session.PW_Contact__r.FirstName);
    }

    private static IdentityDto resolveLoggedInUser() {
        List<User> users = [
            SELECT ContactId, Contact.FirstName
            FROM User
            WHERE Id = :UserInfo.getUserId()
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        if (users.isEmpty()) {
            return new IdentityDto();
        }
        return signedIn('large', users[0].ContactId, users[0].Contact.FirstName);
    }

    @TestVisible
    private static IdentityDto signedIn(String mode, Id contactId, String firstName) {
        IdentityDto identity = new IdentityDto();
        if (contactId == null) {
            return identity;
        }
        identity.signedIn = true;
        identity.mode = mode;
        identity.contactId = contactId;
        identity.firstName = firstName;
        return identity;
    }

    private static Boolean isWellFormed(String key) {
        return key.length() >= MIN_KEY_LENGTH &&
            key.length() <= MAX_KEY_LENGTH &&
            KEY_FORMAT.matcher(key).matches();
    }

    @TestVisible
    private static Boolean constantTimeEquals(String left, String right) {
        if (left == null || right == null || left.length() != right.length()) {
            return false;
        }
        Integer diff = 0;
        for (Integer i = 0; i < left.length(); i++) {
            diff |= left.charAt(i) ^ right.charAt(i);
        }
        return diff == 0;
    }
}
