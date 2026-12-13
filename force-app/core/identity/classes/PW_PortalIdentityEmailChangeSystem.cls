/**
 * Record access for portal email changes: the Email Change Login Challenges, the Contacts that
 * use an address, and the one Contact field a finished change writes (Email).
 *
 * Why system mode and without sharing: a change is asked for by a signed-in volunteer and confirmed
 * from an emailed link with no session at all, both as the portal guest user, who holds no object
 * or field permissions (the guest-safe endpoint standards). No permission set may create or edit
 * Login Challenges, or read their digests or New Email (red team RT-04), so staff never touch them
 * either. Only `PW_PortalIdentityEmailChangeService` calls this class. Every query filters by a
 * Contact Id the service took from a resolved identity or from a matched challenge, by a link
 * digest, or by an address the service checked; nothing here returns records to a client.
 *
 * Email Change challenges never hold an Email Digest, so the sign-in queries in
 * `PW_IdentitySystem`, which look challenges up by email digest, never see them, and a sign-in
 * link check made with an email change key finds no address to sign in with.
 */
public without sharing class PW_PortalIdentityEmailChangeSystem {
    /** The most challenges one read returns. */
    public static final Integer MAX_ROWS = 200;
    /** The Purpose of every challenge this class reads. */
    public static final String PURPOSE_EMAIL_CHANGE = 'Email Change';

    /**
     * Reads and locks a Contact's email changes that are not used or cancelled yet, expired or
     * not, so a new change can cancel them and clear their New Email.
     * @param contactId the resolved identity's Contact
     * @return the open changes
     */
    public static List<PW_Login_Challenge__c> openChangesFor(Id contactId) {
        return [
            SELECT Id, PW_Consumed__c, PW_New_Email__c
            FROM PW_Login_Challenge__c
            WHERE PW_Contact__c = :contactId AND PW_Purpose__c = :PURPOSE_EMAIL_CHANGE AND PW_Consumed__c = FALSE
            WITH SYSTEM_MODE
            LIMIT :MAX_ROWS
            FOR UPDATE
        ];
    }

    /**
     * Reads and locks the open email changes (not used, not expired, with a Contact) whose link
     * digest matches, with the Contact's current address and Preferred Language.
     * @param linkDigest SHA-256 hex digest of the key from the link
     * @param now the time the key is checked at
     * @return the matching changes; at most one, since Link Digest is unique
     */
    public static List<PW_Login_Challenge__c> openChangesByDigest(String linkDigest, Datetime now) {
        return [
            SELECT
                Id,
                PW_Contact__c,
                PW_Contact__r.Email,
                PW_Contact__r.PW_Preferred_Language__c,
                PW_Link_Digest__c,
                PW_Stage__c,
                PW_New_Email__c,
                PW_Expires_At__c,
                PW_Consumed__c
            FROM PW_Login_Challenge__c
            WHERE
                PW_Link_Digest__c = :linkDigest
                AND PW_Purpose__c = :PURPOSE_EMAIL_CHANGE
                AND PW_Consumed__c = FALSE
                AND PW_Expires_At__c > :now
                AND PW_Contact__c != NULL
            WITH SYSTEM_MODE
            LIMIT 2
            FOR UPDATE
        ];
    }

    /**
     * Says whether any Contact other than this one uses an address. Email is matched without
     * regard to case, as Salesforce compares it.
     * @param contactId the Contact the address would move to
     * @param normalizedEmail the address, trimmed and lowercase
     * @return true when another Contact has it
     */
    public static Boolean usedByAnother(Id contactId, String normalizedEmail) {
        return [
                SELECT Id
                FROM Contact
                WHERE Email = :normalizedEmail AND Id != :contactId
                WITH SYSTEM_MODE
                LIMIT 1
            ]
            .size() > 0;
    }

    /**
     * Saves new and changed email changes in one save, such as a new change and the earlier ones
     * it cancels.
     * @param changes saved challenges with changed fields, and unsaved ones
     */
    public static void saveChanges(List<PW_Login_Challenge__c> changes) {
        Database.upsert(changes, AccessLevel.SYSTEM_MODE);
    }

    /**
     * Moves a Contact to a new address, setting only Email. The Contact trigger then ends every
     * portal session and open challenge the Contact has (red team RT-02).
     * @param contactId the Contact of a verified change
     * @param newEmail the verified address
     */
    public static void changeEmail(Id contactId, String newEmail) {
        Database.update(new Contact(Id = contactId, Email = newEmail), AccessLevel.SYSTEM_MODE);
    }
}
