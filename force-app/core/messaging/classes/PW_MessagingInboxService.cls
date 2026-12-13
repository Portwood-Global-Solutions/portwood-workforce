/**
 * The Inbox part of the Messaging service: two-way messages between staff and volunteers.
 *
 * Staff operations run in user mode through PW_MessagingInboxSelector. Portal operations get an
 * identity already resolved by PW_GuestMessagingResource and read and write through
 * PW_MessagingInboxSystem, limited to that identity's Contact and rate limited there.
 */
public with sharing class PW_MessagingInboxService implements PW_IMessagingInboxService {
    /** The most conversations the Messages screen asks for at once. */
    public static final Integer MAX_THREADS = 200;
    /** The longest search text. */
    public static final Integer MAX_SEARCH = 80;
    /** The longest message body. */
    public static final Integer MAX_BODY = 32768;
    /** The most messages the staff inbox reads in one call (the contract's row budget). */
    public static final Integer MAX_ROWS = 5000;
    /** The most messages a volunteer sees in the portal. */
    public static final Integer MAX_MY_MESSAGES = 200;
    /** The template a coordinator's reply goes out with. */
    public static final String STAFF_REPLY_TEMPLATE = 'PW_Staff_Reply';

    private static final Integer PREVIEW_LENGTH = 255;
    private static final String INBOUND = 'Inbound';
    private static final String OUTBOUND = 'Outbound';
    private static final String READ = 'Read';
    private static final String PORTAL_MESSAGES_PATH = '/#/messages';
    private static final String DEFAULT_LANGUAGE = 'en_US';

    /** Emails to reserve before a reply is sent; tests raise it past the org's daily limit. */
    @TestVisible
    private static Integer emailsToReserve = 1;

    /**
     * Conversations for the Messages screen, one per volunteer, the newest conversation first.
     * @param query which conversations to show
     * @return the conversations
     */
    public List<PW_ThreadViewDto> listThreads(PW_ThreadQueryDto query) {
        validate(query);
        if (!PW_Message__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).isAccessible()) {
            return new List<PW_ThreadViewDto>();
        }
        List<PW_Message__c> messages = new PW_MessagingInboxSelector()
            .selectRecentConversations(query.searchText, MAX_ROWS);
        Conversations conversations = new Conversations();
        return conversations.keep(conversations.threadsOf(messages), query);
    }

    /**
     * A coordinator answers a volunteer by email with template PW_Staff_Reply; the reply is logged
     * on the thread.
     * @param reply the answer
     * @return the logged message
     */
    public PW_MessageViewDto replyToVolunteer(PW_StaffReplyDto reply) {
        if (reply?.contactId?.getSObjectType() != Contact.SObjectType) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'A reply needs a Contact');
        }
        validateBody(reply.bodyText);
        Contact person = new PW_MessagingInboxSelector.Contacts().selectOne(reply.contactId);
        if (person == null || String.isBlank(person.Email)) {
            throw PW_Exception.validation(
                PW_Exception.LABEL_VALIDATION,
                'The Contact is not visible or has no email address'
            );
        }
        List<PW_Message__c> earlier = new PW_MessagingInboxSelector().selectReplyContext(reply.inReplyToId, person.Id);
        String threadRef = PW_MessagingInboxSystem.threadRefFor(staffOriginal(reply, earlier));
        StaffReplyEmail email = new StaffReplyEmail();
        email.reserve();
        PW_Message__c message = new PW_Message__c(
            PW_Contact__c = person.Id,
            PW_Direction__c = OUTBOUND,
            PW_Channel__c = 'Email',
            PW_Subject__c = email.labelIn('PW_Email_Staff_Reply_Subject', person),
            PW_Body__c = reply.bodyText,
            PW_Email_Address__c = person.Email,
            PW_Template_Name__c = STAFF_REPLY_TEMPLATE,
            PW_Thread_Ref__c = threadRef,
            PW_Sent_By__c = UserInfo.getUserId(),
            PW_Sent_At__c = Datetime.now()
        );
        email.send(message, person);
        // One save logs the reply and marks what the volunteer wrote as read.
        List<PW_Message__c> saves = new List<PW_Message__c>{ message };
        for (PW_Message__c seen : earlier) {
            if (seen.PW_Direction__c == INBOUND && seen.PW_Status__c != READ) {
                saves.add(new PW_Message__c(Id = seen.Id, PW_Status__c = READ, PW_Read_At__c = message.PW_Sent_At__c));
            }
        }
        Database.upsert(saves, AccessLevel.USER_MODE);
        return toView(message, person.Name);
    }

    /**
     * The signed-in volunteer's conversation with the org, oldest first.
     * @param identity the resolved portal identity
     * @return the volunteer's messages
     */
    public List<PW_MessageViewDto> listMyMessages(PW_Identity identity) {
        Id contactId = requireSelf(identity);
        List<PW_Message__c> newestFirst = PW_MessagingInboxSystem.messagesOfContact(contactId, MAX_MY_MESSAGES);
        List<PW_MessageViewDto> views = new List<PW_MessageViewDto>();
        for (Integer i = newestFirst.size() - 1; i >= 0; i--) {
            views.add(toView(newestFirst[i], newestFirst[i].PW_Contact__r.Name));
        }
        return views;
    }

    /**
     * The signed-in volunteer writes to the org from the portal.
     * @param identity the resolved portal identity
     * @param bodyText what they wrote
     * @param inReplyToId the message they answer, which must be theirs; optional
     * @return the logged message
     */
    public PW_MessageViewDto replyAsVolunteer(PW_Identity identity, String bodyText, Id inReplyToId) {
        Id contactId = requireSelf(identity);
        validateBody(bodyText);
        PW_MessagingInboxSystem.Saved saved = PW_MessagingInboxSystem.saveInbound(contactId, bodyText, inReplyToId);
        return toView(saved.message, saved.contactName);
    }

    /**
     * Turns a message into the allow-listed view a screen or the portal sees.
     * @param message the message
     * @param contactName the person's name
     * @return the view
     */
    @TestVisible
    private static PW_MessageViewDto toView(PW_Message__c message, String contactName) {
        PW_MessageViewDto view = new PW_MessageViewDto();
        view.messageId = message.Id;
        view.contactId = message.PW_Contact__c;
        view.contactName = contactName;
        view.direction = message.PW_Direction__c;
        view.subject = message.PW_Subject__c;
        view.preview = (message.PW_Body__c ?? '').abbreviate(PREVIEW_LENGTH);
        view.status = message.PW_Status__c;
        view.sentAt = message.PW_Sent_At__c;
        view.relatedRecordId = message.PW_Related_Record_Id__c;
        return view;
    }

    private static void validate(PW_ThreadQueryDto query) {
        Integer limitCount = query?.limitCount ?? 0;
        Integer searchLength = query?.searchText?.length() ?? 0;
        if (limitCount < 1 || limitCount > MAX_THREADS || searchLength > MAX_SEARCH) {
            throw PW_Exception.validation(
                PW_Exception.LABEL_VALIDATION,
                'limitCount must be 1 to 200 and searchText at most 80'
            );
        }
    }

    private static void validateBody(String bodyText) {
        if (String.isBlank(bodyText) || bodyText.length() > MAX_BODY) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'A message needs 1 to 32768 characters');
        }
    }

    private static PW_Message__c staffOriginal(PW_StaffReplyDto reply, List<PW_Message__c> earlier) {
        for (PW_Message__c message : earlier) {
            if (message.Id == reply.inReplyToId) {
                return message;
            }
        }
        if (reply.inReplyToId != null) {
            throw PW_Exception.validation(
                PW_Exception.LABEL_VALIDATION,
                'inReplyToId is not a message of this Contact'
            );
        }
        return null;
    }

    private static Id requireSelf(PW_Identity identity) {
        if (identity == null || !identity.hasScope(PW_Identity.SCOPE_SELF)) {
            throw PW_Exception.notAuthorized('The inbox needs a signed-in volunteer');
        }
        return identity.contactId;
    }

    /**
     * Builds the Messages screen's conversations from the messages read.
     */
    private class Conversations {
        /**
         * Groups messages read newest first into one conversation per volunteer, newest first.
         * @param newestFirst the messages
         * @return the conversations
         */
        List<PW_ThreadViewDto> threadsOf(List<PW_Message__c> newestFirst) {
            Map<Id, PW_ThreadViewDto> threadByContact = new Map<Id, PW_ThreadViewDto>();
            List<PW_ThreadViewDto> threads = new List<PW_ThreadViewDto>();
            for (PW_Message__c message : newestFirst) {
                PW_ThreadViewDto thread = threadByContact.get(message.PW_Contact__c);
                if (thread == null) {
                    thread = new PW_ThreadViewDto();
                    thread.contactId = message.PW_Contact__c;
                    thread.contactName = message.PW_Contact__r.Name;
                    thread.unread = 0;
                    thread.messages = new List<PW_MessageViewDto>();
                    threadByContact.put(message.PW_Contact__c, thread);
                    threads.add(thread);
                }
                thread.messages.add(toView(message, message.PW_Contact__r.Name));
                thread.unread += isUnread(message) ? 1 : 0;
            }
            return threads;
        }

        /**
         * Says whether staff have not read a message yet.
         * @param message the message
         * @return true for an inbound message not marked Read
         */
        Boolean isUnread(PW_Message__c message) {
            return message.PW_Direction__c == INBOUND && message.PW_Status__c != READ;
        }

        /**
         * The conversations the query asks for, up to its limit.
         * @param threads every conversation, newest first
         * @param query which conversations to show
         * @return the conversations kept
         */
        List<PW_ThreadViewDto> keep(List<PW_ThreadViewDto> threads, PW_ThreadQueryDto query) {
            List<PW_ThreadViewDto> kept = new List<PW_ThreadViewDto>();
            Integer index = 0;
            while (kept.size() < query.limitCount && index < threads.size()) {
                PW_ThreadViewDto thread = threads[index++];
                if (query.unreadOnly != true || thread.unread > 0) {
                    kept.add(thread);
                }
            }
            return kept;
        }
    }

    /**
     * The email that carries a coordinator's reply, from template PW_Staff_Reply in the volunteer's
     * language.
     */
    private class StaffReplyEmail {
        /**
         * Reserves the email before anything is saved, so a reply past the daily limit is refused.
         */
        void reserve() {
            try {
                Messaging.reserveSingleEmailCapacity(emailsToReserve);
            } catch (System.HandledException error) {
                throw PW_Exception.validation('PW_Error_Msg_Daily_Limit', error.getMessage());
            }
        }

        /**
         * Sends the reply and records on the message whether it went out.
         * @param message the unsaved reply
         * @param person the volunteer it goes to
         */
        void send(PW_Message__c message, Contact person) {
            String base = PW_PortalAddress.baseUrl() ?? '';
            Messaging.SingleEmailMessage email = new Messaging.SingleEmailMessage();
            email.setTargetObjectId(person.Id);
            email.setSaveAsActivity(false);
            email.setUseSignature(false);
            email.setSubject(message.PW_Subject__c);
            email.setPlainTextBody(
                labelIn('PW_Email_Staff_Reply_Body', person)
                    .replace('{message}', message.PW_Body__c)
                    .replace('{link}', base + PORTAL_MESSAGES_PATH)
            );
            message.PW_Status__c = 'Sent';
            try {
                Messaging.sendEmail(new List<Messaging.SingleEmailMessage>{ email });
            } catch (System.EmailException error) {
                message.PW_Status__c = 'Failed';
                message.PW_Error_Detail__c = error.getMessage().abbreviate(255);
            }
        }

        /**
         * Reads a label in the volunteer's language.
         * @param key the custom label
         * @param person the volunteer
         * @return the text
         */
        String labelIn(String key, Contact person) {
            return System.Label.get('', key, person.PW_Preferred_Language__c ?? DEFAULT_LANGUAGE);
        }
    }
}
