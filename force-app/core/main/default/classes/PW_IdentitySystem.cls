/**
 * Record access for portal sign-in: Portal Sessions, Login Challenges, the Contact, User, or kiosk
 * device behind them, the sign-in pepper, and the portal site's addresses.
 *
 * Why system mode and without sharing: the portal guest user holds no object permissions and no
 * sharing (by design, see the guest-safe endpoint standards), yet sign-in must find the Contact
 * for an email address, read its address to send the sign-in email, and read and write sessions
 * and challenges before anyone is signed in. No permission set may create or edit sessions or
 * challenges, or read their digests or the pepper (red team RT-04), so staff actions on them (such
 * as revoking a session) also save here, after a user-mode read has shown the user may see them.
 * Only the identity classes call this class: `PW_IdentityResolver`, `PW_MagicLinkService`,
 * `PW_MagicLinkEmailJob`, `PW_LoginChallengeDomain`, `PW_IdentityCleanupJob`, and the Contact and
 * Portal Session trigger handlers. Every query filters by a digest, an Id, or an email address
 * supplied by those classes, and nothing here returns records to a client.
 */
public without sharing class PW_IdentitySystem {
    private static final Integer MAX_ROWS = 2000;
    // Site type of an Experience Builder site built on the LWR runtime, which serves the React portal.
    private static final String REACT_SITE_TYPE = 'ChatterNetworkPicasso';
    private static String pepperValue;

    /**
     * The org's sign-in pepper: a random value mixed into every sign-in code digest, so a code
     * digest copied out of the org cannot be reversed by trying all million codes. Made and saved
     * on first use in a protected hierarchy setting that no permission set can read; when two
     * requests make one at once, the first saved wins.
     * @return 64 hex characters
     */
    public static String pepper() {
        if (String.isNotBlank(pepperValue)) {
            return pepperValue;
        }
        // getOrgDefaults never returns null: with no saved value it returns an empty setting.
        PW_Identity_Setting__c setting = PW_Identity_Setting__c.getOrgDefaults();
        pepperValue = String.isNotBlank(setting.PW_Pepper__c) ? setting.PW_Pepper__c : makePepper(setting.Id);
        return pepperValue;
    }

    /**
     * Reads sessions that can still sign in: not revoked, not expired, with a Contact or a kiosk
     * device. The resolver then checks that each still matches its person or its kiosk.
     * @param digests session digests
     * @return the matching sessions
     */
    public static List<PW_Portal_Session__c> activeSessionsByDigest(Set<String> digests) {
        Datetime now = Datetime.now();
        return [
            SELECT
                Id,
                PW_Contact__c,
                PW_Contact__r.Email,
                PW_Issued_Contact_Id__c,
                PW_Email_Digest__c,
                PW_Session_Digest__c,
                PW_Mode__c,
                PW_Expires_At__c,
                PW_Last_Used_At__c,
                PW_Kiosk_Device__c,
                PW_Kiosk_Device__r.PW_Active__c,
                PW_Kiosk_Device__r.PW_Paired_On__c,
                CreatedDate
            FROM PW_Portal_Session__c
            WHERE
                PW_Session_Digest__c IN :digests
                AND PW_Revoked__c = FALSE
                AND PW_Expires_At__c > :now
                AND (PW_Contact__c != NULL
                OR PW_Kiosk_Device__c != NULL)
            WITH SYSTEM_MODE
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * Saves new sessions.
     * @param sessions unsaved sessions
     */
    public static void insertSessions(List<PW_Portal_Session__c> sessions) {
        Database.insert(sessions, AccessLevel.SYSTEM_MODE);
    }

    /**
     * Saves changes to sessions, such as the last-used time.
     * @param sessions saved sessions with changed fields
     */
    public static void updateSessions(List<PW_Portal_Session__c> sessions) {
        Database.update(sessions, AccessLevel.SYSTEM_MODE);
    }

    /**
     * Saves last-used times. Rows that cannot be saved (for example, locked by a parallel request)
     * are skipped, because a missed last-used time must never fail a request.
     * @param sessions sessions with only Id and PW_Last_Used_At__c set
     * @return the number of sessions saved
     */
    public static Integer touchSessions(List<PW_Portal_Session__c> sessions) {
        Integer saved = 0;
        for (Database.SaveResult result : Database.update(sessions, false, AccessLevel.SYSTEM_MODE)) {
            if (result.isSuccess()) {
                saved++;
            }
        }
        return saved;
    }

    /**
     * Revokes the sessions with these digests.
     * @param digests session digests
     * @return the number of sessions revoked
     */
    public static Integer revokeByDigest(Set<String> digests) {
        List<PW_Portal_Session__c> sessions = [
            SELECT Id, PW_Revoked__c
            FROM PW_Portal_Session__c
            WHERE PW_Session_Digest__c IN :digests AND PW_Revoked__c = FALSE
            WITH SYSTEM_MODE
            LIMIT :MAX_ROWS
        ];
        for (PW_Portal_Session__c session : sessions) {
            session.PW_Revoked__c = true;
        }
        Database.update(sessions, AccessLevel.SYSTEM_MODE);
        return sessions.size();
    }

    /**
     * Revokes sessions by Id, setting only Revoked. Callers read the sessions in user mode first,
     * so only someone who may see a session can revoke it.
     * @param sessionIds the sessions
     * @return the number of sessions revoked
     */
    public static Integer revokeSessionsById(Set<Id> sessionIds) {
        List<PW_Portal_Session__c> sessions = new List<PW_Portal_Session__c>();
        for (Id sessionId : sessionIds) {
            sessions.add(new PW_Portal_Session__c(Id = sessionId, PW_Revoked__c = true));
        }
        Database.update(sessions, AccessLevel.SYSTEM_MODE);
        return sessions.size();
    }

    /**
     * Ends every way these Contacts are signed in or signing in: revokes their active sessions
     * and closes their open challenges. Runs when a Contact is deleted or merged away or its email
     * address changes (red team RT-02).
     * @param contactIds the Contacts
     */
    public static void endSignInsForContacts(Set<Id> contactIds) {
        List<PW_Portal_Session__c> sessions = [
            SELECT Id, PW_Revoked__c
            FROM PW_Portal_Session__c
            WHERE PW_Contact__c IN :contactIds AND PW_Revoked__c = FALSE
            WITH SYSTEM_MODE
            LIMIT :MAX_ROWS
        ];
        for (PW_Portal_Session__c session : sessions) {
            session.PW_Revoked__c = true;
        }
        List<PW_Login_Challenge__c> challenges = [
            SELECT Id, PW_Consumed__c
            FROM PW_Login_Challenge__c
            WHERE PW_Contact__c IN :contactIds AND PW_Consumed__c = FALSE
            WITH SYSTEM_MODE
            LIMIT :MAX_ROWS
        ];
        for (PW_Login_Challenge__c challenge : challenges) {
            challenge.PW_Consumed__c = true;
        }
        List<SObject> ended = new List<SObject>();
        ended.addAll(sessions);
        ended.addAll(challenges);
        Database.update(ended, AccessLevel.SYSTEM_MODE);
    }

    /**
     * Reads Contacts' email addresses, to bind a session to them or to send a sign-in email.
     * @param contactIds the Contacts
     * @return the Contacts with Id and Email, by Id
     */
    public static Map<Id, Contact> contactsById(Set<Id> contactIds) {
        return new Map<Id, Contact>(
            [SELECT Id, Email FROM Contact WHERE Id IN :contactIds WITH SYSTEM_MODE LIMIT :MAX_ROWS]
        );
    }

    /**
     * Finds the secure address of an active Experience Builder site (the React portal), as the
     * platform reports it. Used to build sign-in links: the Visualforce path of the same site
     * (what `Site.getBaseUrl()` returns in guest Apex) does not serve the portal (red team RT-08).
     * @param siteLabel the site's label, which matches its Experience Cloud site name
     * @return the site's https address, or null when there is no such active site
     */
    public static String portalSiteUrl(String siteLabel) {
        // SiteDetail's DurableId is the site's 15-character Id.
        Set<String> durableIds = new Set<String>();
        for (Id siteId : portalSiteIds(siteLabel)) {
            durableIds.add(String.valueOf(siteId).left(15));
        }
        List<SiteDetail> details = [
            SELECT SecureUrl
            FROM SiteDetail
            WHERE DurableId IN :durableIds
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        return details.isEmpty() ? null : details[0].SecureUrl;
    }

    /**
     * The domains that serve the portal: those of the active Portwood portal site (its custom
     * domains included), lowercase. Portal Address must be on one of them, so never the org's
     * Salesforce Sites domain or another site's domain, which do not serve the portal (red team
     * note R2).
     * @return the domains
     */
    public static Set<String> siteHosts() {
        Set<Id> siteIds = portalSiteIds(PW_PortalAddress.SITE_LABEL);
        Set<String> hosts = new Set<String>();
        for (DomainSite served : [
            SELECT Domain.Domain
            FROM DomainSite
            WHERE SiteId IN :siteIds
            WITH SYSTEM_MODE
            LIMIT :MAX_ROWS
        ]) {
            hosts.add(served.Domain.Domain.toLowerCase());
        }
        return hosts;
    }

    // The active Experience Builder site on the LWR runtime with this label: the one that serves
    // the React portal.
    private static Set<Id> portalSiteIds(String siteLabel) {
        return new Map<Id, Site>(
                [
                    SELECT Id
                    FROM Site
                    WHERE MasterLabel = :siteLabel AND SiteType = :REACT_SITE_TYPE AND Status = 'Active'
                    WITH SYSTEM_MODE
                    ORDER BY CreatedDate, Id
                    LIMIT 1
                ]
            )
            .keySet();
    }

    /**
     * Returns the Contact behind a user, or null for internal and guest users.
     * @param userId the user
     * @return the Contact Id or null
     */
    public static Id contactIdForUser(Id userId) {
        List<User> users = [SELECT ContactId FROM User WHERE Id = :userId WITH SYSTEM_MODE LIMIT 1];
        return users.isEmpty() ? null : users[0].ContactId;
    }

    /**
     * Finds the Contact for each email address. When several Contacts share an address, the one
     * made first wins (CreatedDate, then Id), the order intake uses to link an application to an
     * email. Editing a Contact never changes the answer, so whoever makes or edits a later Contact
     * with the same address cannot take over the first one's sign-in (red team RT-39).
     * @param normalizedEmails lowercase, trimmed addresses
     * @return Contact Id by normalized address; addresses with no Contact are absent
     */
    public static Map<String, Id> contactIdsByEmail(Set<String> normalizedEmails) {
        Map<String, Id> byEmail = new Map<String, Id>();
        for (Contact person : [
            SELECT Id, Email
            FROM Contact
            WHERE Email IN :normalizedEmails
            WITH SYSTEM_MODE
            ORDER BY CreatedDate ASC, Id ASC
            LIMIT :MAX_ROWS
        ]) {
            String key = PW_Digest.normalizeEmail(person.Email);
            if (!byEmail.containsKey(key)) {
                byEmail.put(key, person.Id);
            }
        }
        return byEmail;
    }

    /**
     * Saves new and changed login challenges in one save, such as a new challenge and the older
     * ones it retires.
     * @param challenges saved challenges with changed fields, and unsaved challenges
     */
    public static void saveChallenges(List<PW_Login_Challenge__c> challenges) {
        Database.upsert(challenges, AccessLevel.SYSTEM_MODE);
    }

    /**
     * Saves changes to login challenges.
     * @param challenges saved challenges with changed fields
     */
    public static void updateChallenges(List<PW_Login_Challenge__c> challenges) {
        Database.update(challenges, AccessLevel.SYSTEM_MODE);
    }

    /**
     * Reads and locks open challenges (not consumed, not expired) by link digest.
     * @param digests link digests
     * @return the matching challenges
     */
    public static List<PW_Login_Challenge__c> openChallengesByLinkDigest(Set<String> digests) {
        Datetime now = Datetime.now();
        return [
            SELECT
                Id,
                Name,
                CreatedDate,
                PW_Contact__c,
                PW_Contact__r.Email,
                PW_Email_Digest__c,
                PW_Otp_Digest__c,
                PW_Link_Digest__c,
                PW_Attempts__c
            FROM PW_Login_Challenge__c
            WHERE PW_Link_Digest__c IN :digests AND PW_Consumed__c = FALSE AND PW_Expires_At__c > :now
            WITH SYSTEM_MODE
            LIMIT :MAX_ROWS
            FOR UPDATE
        ];
    }

    /**
     * Reads and locks open challenges (not consumed, not expired) by email digest.
     * @param digests email digests
     * @return the matching challenges
     */
    public static List<PW_Login_Challenge__c> openChallengesByEmailDigest(Set<String> digests) {
        Datetime now = Datetime.now();
        return [
            SELECT
                Id,
                Name,
                CreatedDate,
                PW_Contact__c,
                PW_Contact__r.Email,
                PW_Email_Digest__c,
                PW_Otp_Digest__c,
                PW_Link_Digest__c,
                PW_Attempts__c
            FROM PW_Login_Challenge__c
            WHERE PW_Email_Digest__c IN :digests AND PW_Consumed__c = FALSE AND PW_Expires_At__c > :now
            WITH SYSTEM_MODE
            LIMIT :MAX_ROWS
            FOR UPDATE
        ];
    }

    @TestVisible
    private static String makePepper(Id settingId) {
        PW_Identity_Setting__c setting = new PW_Identity_Setting__c(PW_Pepper__c = PW_Digest.randomHex());
        Database.SaveResult result;
        if (settingId == null) {
            setting.SetupOwnerId = UserInfo.getOrganizationId();
            result = Database.insert(setting, false, AccessLevel.SYSTEM_MODE);
        } else {
            setting.Id = settingId;
            result = Database.update(setting, false, AccessLevel.SYSTEM_MODE);
        }
        if (result.isSuccess()) {
            return setting.PW_Pepper__c;
        }
        Id orgId = UserInfo.getOrganizationId();
        List<PW_Identity_Setting__c> saved = [
            SELECT PW_Pepper__c
            FROM PW_Identity_Setting__c
            WHERE SetupOwnerId = :orgId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        if (saved.isEmpty() || String.isBlank(saved[0].PW_Pepper__c)) {
            throw new PW_Exception('The sign-in pepper could not be saved: ' + result.getErrors());
        }
        return saved[0].PW_Pepper__c;
    }
}
