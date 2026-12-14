/**
 * Record access for templated email: the recipient's address and email preferences, the Message
 * log rows that record each send, and the organization-wide sender address.
 *
 * Why system mode and without sharing: `Messaging.sendTemplated` is a system operation that other
 * services call after their own checks, often from the portal, where the running user is the
 * guest user. The guest user holds no object permissions and no sharing by design (see the
 * guest-safe endpoint standards), yet a volunteer who signs up for a shift must get the
 * confirmation email, which needs the Contact's address and preferences and a Message log row.
 * The guest caller has already been resolved through `PW_IdentityResolver` by the generated guest
 * resource before any service reaches Messaging. Only `PW_MessagingSendsService` and
 * `PW_HeldSendJob` call this class; every query filters by Ids those classes pass in, the field
 * lists are limited to what an email needs, and nothing here returns records to a client.
 */
public without sharing class PW_MessagingSendsSystem {
    /**
     * Reads the address and email preferences of the Contacts a send names.
     * @param contactIds the Contacts
     * @return the Contacts by Id; deleted ones are missing
     */
    public static Map<Id, Contact> contactsForSend(Set<Id> contactIds) {
        if (contactIds == null || contactIds.isEmpty()) {
            return new Map<Id, Contact>();
        }
        return new Map<Id, Contact>(
            [
                SELECT
                    Id,
                    Email,
                    HasOptedOutOfEmail,
                    PW_Email_Opt_In__c,
                    PW_Reminders_Enabled__c,
                    PW_Preferred_Channel__c,
                    PW_Preferred_Language__c,
                    PW_Quiet_Start_Hour__c,
                    PW_Quiet_End_Hour__c
                FROM Contact
                WHERE Id IN :contactIds
                WITH SYSTEM_MODE
            ]
        );
    }

    /**
     * Reads the address and language of the staff Users a send names.
     * @param userIds the Users
     * @return the active Users by Id
     */
    public static Map<Id, User> usersForSend(Set<Id> userIds) {
        if (userIds == null || userIds.isEmpty()) {
            return new Map<Id, User>();
        }
        return new Map<Id, User>(
            [
                SELECT Id, Email, LanguageLocaleKey
                FROM User
                WHERE Id IN :userIds AND IsActive = TRUE
                WITH SYSTEM_MODE
            ]
        );
    }

    /**
     * Saves new Message log rows. A row the database refuses fails alone.
     * @param messages the rows
     * @return one save result per row, in order
     */
    public static List<Database.SaveResult> insertMessages(List<PW_Message__c> messages) {
        return Database.insert(messages, false, AccessLevel.SYSTEM_MODE);
    }

    /**
     * Reads the Messages that are still Queued, so each is sent at most once.
     * @param messageIds the Messages
     * @return the still-queued Messages
     */
    public static List<PW_Message__c> queuedMessages(Set<Id> messageIds) {
        if (messageIds == null || messageIds.isEmpty()) {
            return new List<PW_Message__c>();
        }
        return [
            SELECT Id, PW_Status__c, PW_Email_Address__c, PW_Subject__c, PW_Body__c, PW_Related_Record_Id__c
            FROM PW_Message__c
            WHERE Id IN :messageIds AND PW_Status__c = 'Queued'
            WITH SYSTEM_MODE
        ];
    }

    /**
     * Saves the outcome of a delivery (Status, Sent At, Error Detail).
     * @param messages the Messages with their new values
     */
    public static void saveDelivery(List<PW_Message__c> messages) {
        if (messages != null && !messages.isEmpty()) {
            Database.update(messages, false, AccessLevel.SYSTEM_MODE);
        }
    }

    /**
     * Finds the verified organization-wide address Portwood sends from.
     * @param address Sender Address from Portwood Settings
     * @return its Id, or null when blank or not set up
     */
    public static Id senderAddressId(String address) {
        if (String.isBlank(address)) {
            return null;
        }
        List<OrgWideEmailAddress> found = [
            SELECT Id
            FROM OrgWideEmailAddress
            WHERE Address = :address
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        return found.isEmpty() ? null : found[0].Id;
    }
}
