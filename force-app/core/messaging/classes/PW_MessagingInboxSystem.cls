/**
 * Record access for the portal side of the Messaging inbox: a signed-in volunteer reads their own
 * conversation and writes to the org.
 *
 * Why system mode and without sharing: in small org mode the volunteer is the portal guest user,
 * which holds no object permissions and no sharing (by design, see the guest-safe endpoint
 * standards). Only PW_MessagingInboxService calls this class, after PW_IdentityResolver has
 * resolved the session. Every query filters by the resolved identity's Contact, so a volunteer
 * never reads or answers a Message that is not theirs, and nothing here returns records to a
 * client: the service turns them into MessageView DTOs.
 *
 * Staff side: Messages are never shared (A23), so a coordinator who answers a volunteer cannot
 * save the volunteer's Message as Read in user mode unless they own it. The service reads the
 * thread in user mode first, and only those Messages are marked Read here.
 */
public without sharing class PW_MessagingInboxSystem {
    /** The Message fields the inbox reads, for staff and volunteers alike. */
    public static final List<Schema.SObjectField> MESSAGE_FIELDS = new List<Schema.SObjectField>{
        PW_Message__c.PW_Contact__c,
        PW_Message__c.PW_Direction__c,
        PW_Message__c.PW_Subject__c,
        PW_Message__c.PW_Body__c,
        PW_Message__c.PW_Status__c,
        PW_Message__c.PW_Sent_At__c,
        PW_Message__c.PW_Related_Record_Id__c,
        PW_Message__c.PW_Thread_Ref__c
    };

    /** Portal messages one volunteer may send in one window. */
    public static final Integer REPLIES_PER_CONTACT = 10;
    /** Portal messages one network may send in one window. */
    public static final Integer REPLIES_PER_NETWORK = 30;
    /** The rate-limit window for portal messages, in seconds. */
    public static final Integer REPLY_WINDOW_SECONDS = 3600;

    /** Statuses of messages that went out or came in; held and stopped bulk sends never show. */
    public static final Set<String> SHOWN_STATUSES = new Set<String>{
        'Sent',
        'Delivered',
        'Bounced',
        'Failed',
        'Received',
        'Read'
    };

    /**
     * Reads the newest messages to or from one volunteer, newest first.
     * @param contactId the resolved identity's Contact
     * @param maxRows the most messages to read
     * @return the messages
     */
    public static List<PW_Message__c> messagesOfContact(Id contactId, Integer maxRows) {
        return [
            SELECT
                Id,
                PW_Contact__c,
                PW_Contact__r.Name,
                PW_Direction__c,
                PW_Subject__c,
                PW_Body__c,
                PW_Status__c,
                PW_Sent_At__c,
                PW_Related_Record_Id__c,
                PW_Thread_Ref__c
            FROM PW_Message__c
            WHERE
                PW_Contact__c = :contactId
                AND PW_User__c = NULL
                AND PW_Sent_At__c != NULL
                AND PW_Status__c IN :SHOWN_STATUSES
            WITH SYSTEM_MODE
            ORDER BY PW_Sent_At__c DESC, Id DESC
            LIMIT :maxRows
        ];
    }

    /**
     * Reads one message, only when it belongs to the volunteer.
     * @param messageId the message the volunteer answers
     * @param contactId the resolved identity's Contact
     * @return the message, or null when it is not theirs
     */
    public static PW_Message__c messageOfContact(Id messageId, Id contactId) {
        List<PW_Message__c> found = [
            SELECT Id, PW_Contact__c, PW_Contact__r.Name, PW_Related_Record_Id__c, PW_Thread_Ref__c
            FROM PW_Message__c
            WHERE Id = :messageId AND PW_Contact__c = :contactId AND PW_User__c = NULL
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        return found.isEmpty() ? null : found[0];
    }

    /**
     * Reads the volunteer's name.
     * @param contactId the resolved identity's Contact
     * @return the name, or null when the Contact is gone
     */
    public static String contactName(Id contactId) {
        List<Contact> found = [SELECT Name FROM Contact WHERE Id = :contactId WITH SYSTEM_MODE LIMIT 1];
        return found.isEmpty() ? null : found[0].Name;
    }

    /**
     * Counts a portal message against the volunteer's and the network's limits, then saves it on
     * the thread of the message they answer.
     * @param contactId the resolved identity's Contact
     * @param bodyText what they wrote, already checked
     * @param inReplyToId the message they answer, or null
     * @return the saved message and the volunteer's name
     * @throws PW_Exception.RateLimitedException when the volunteer or network wrote too often
     * @throws PW_Exception PW_Error_Not_Found when the message answered is not theirs
     */
    public static Saved saveInbound(Id contactId, String bodyText, Id inReplyToId) {
        countMessage(contactId);
        PW_Message__c original = inReplyToId == null ? null : messageOfContact(inReplyToId, contactId);
        if (inReplyToId != null && original == null) {
            // A21: someone else's message is not found, the same as one that does not exist.
            throw new PW_Exception('The message answered is not the volunteer\'s')
                .withLabelKey(PW_RestSupport.LABEL_NOT_FOUND);
        }
        PW_Message__c message = new PW_Message__c(
            PW_Contact__c = contactId,
            PW_Direction__c = 'Inbound',
            PW_Channel__c = 'Portal',
            PW_Status__c = 'Received',
            PW_Body__c = bodyText,
            PW_Thread_Ref__c = threadRefFor(original),
            PW_Related_Record_Id__c = original?.PW_Related_Record_Id__c,
            PW_Sent_At__c = Datetime.now()
        );
        Database.insert(message, AccessLevel.SYSTEM_MODE);
        return new Saved(message, original == null ? contactName(contactId) : original.PW_Contact__r.Name);
    }

    /**
     * Marks the volunteer's unread Inbound Messages Read once staff answered them.
     * @param seenInUserMode the thread's Messages, read in user mode by the staff member
     */
    public static void markInboundRead(List<PW_Message__c> seenInUserMode) {
        Datetime readAt = Datetime.now();
        List<PW_Message__c> unread = new List<PW_Message__c>();
        for (PW_Message__c message : seenInUserMode) {
            if (message.PW_Direction__c == 'Inbound' && message.PW_Status__c != 'Read') {
                unread.add(new PW_Message__c(Id = message.Id, PW_Status__c = 'Read', PW_Read_At__c = readAt));
            }
        }
        if (!unread.isEmpty()) {
            Database.update(unread, AccessLevel.SYSTEM_MODE);
        }
    }

    /**
     * A message the volunteer wrote, saved, with their name.
     */
    public class Saved {
        /** The saved message. */
        public final PW_Message__c message;
        /** The volunteer's name. */
        public final String contactName;

        /**
         * Pairs a saved message with the volunteer's name.
         * @param message the saved message
         * @param contactName the volunteer's name
         */
        public Saved(PW_Message__c message, String contactName) {
            this.message = message;
            this.contactName = contactName;
        }
    }

    private static void countMessage(Id contactId) {
        Map<String, Boolean> allowed = PW_RateLimiter.tryAcquire(
            new List<PW_RateLimiter.Rule>{
                new PW_RateLimiter.Rule('msg-reply:contact:' + contactId, REPLIES_PER_CONTACT, REPLY_WINDOW_SECONDS),
                new PW_RateLimiter.Rule(
                    'msg-reply:ip:' + PW_SourceNetwork.subject(null),
                    REPLIES_PER_NETWORK,
                    REPLY_WINDOW_SECONDS
                )
            }
        );
        if (allowed.values().contains(false)) {
            throw PW_Exception.rateLimited('Too many portal messages');
        }
    }

    /**
     * The thread a new message joins: the answered message's Thread Key, else its Id, else a new
     * key.
     * @param original the message answered, or null
     * @return the Thread Key
     */
    public static String threadRefFor(PW_Message__c original) {
        if (original == null) {
            return PW_Digest.randomHex().left(12);
        }
        return String.isNotBlank(original.PW_Thread_Ref__c) ? original.PW_Thread_Ref__c : String.valueOf(original.Id);
    }
}
