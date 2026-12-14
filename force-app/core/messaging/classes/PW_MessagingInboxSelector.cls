/**
 * Staff reads for the Messaging inbox: the logged Messages behind the Messages screen and the
 * Contact a coordinator answers. Every query runs in user mode, so a user sees only the Messages
 * and Contacts their permission sets and sharing allow.
 */
public inherited sharing class PW_MessagingInboxSelector extends PW_Selector {
    /**
     * The Message object.
     * @return PW_Message__c
     */
    protected override Schema.SObjectType getSObjectType() {
        return PW_Message__c.SObjectType;
    }

    /**
     * The Message fields the inbox shows.
     * @return the fields
     */
    protected override List<Schema.SObjectField> getFields() {
        return PW_MessagingInboxSystem.MESSAGE_FIELDS;
    }

    /**
     * Newest first, so the first message seen for a Contact is the latest in their thread.
     * @return the order
     */
    protected override String getOrderBy() {
        return 'PW_Sent_At__c DESC, Id DESC';
    }

    /**
     * Reads the newest sent or received messages to or from volunteers, for the Messages screen,
     * each with the person's name.
     * @param searchText words in the person's name or the subject, matched as typed, or blank for all
     * @param maxRows the most messages to read
     * @return the messages, newest first
     */
    public List<PW_Message__c> selectRecentConversations(String searchText, Integer maxRows) {
        Set<String> statuses = PW_MessagingInboxSystem.SHOWN_STATUSES;
        if (String.isBlank(searchText)) {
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
                    PW_Related_Record_Id__c
                FROM PW_Message__c
                WHERE
                    PW_Contact__c != NULL
                    AND PW_User__c = NULL
                    AND PW_Sent_At__c != NULL
                    AND PW_Status__c IN :statuses
                WITH USER_MODE
                ORDER BY PW_Sent_At__c DESC, Id DESC
                LIMIT :maxRows
            ];
        }
        String pattern = '%' + searchText.trim().replace('\\', '\\\\').replace('%', '\\%').replace('_', '\\_') + '%';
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
                PW_Related_Record_Id__c
            FROM PW_Message__c
            WHERE
                PW_Contact__c != NULL
                AND PW_User__c = NULL
                AND PW_Sent_At__c != NULL
                AND PW_Status__c IN :statuses
                AND (PW_Contact__r.Name LIKE :pattern
                OR PW_Subject__c LIKE :pattern)
            WITH USER_MODE
            ORDER BY PW_Sent_At__c DESC, Id DESC
            LIMIT :maxRows
        ];
    }

    /**
     * Reads one message, only when it belongs to the Contact.
     * @param messageId the message
     * @param contactId the Contact it must belong to
     * @return the message, or null when it is blank, not a Message, hidden from the user, or
     *     someone else's
     */
    public PW_Message__c selectOfContact(Id messageId, Id contactId) {
        if (messageId?.getSObjectType() != PW_Message__c.SObjectType) {
            return null;
        }
        List<PW_Message__c> found = (List<PW_Message__c>) queryWhere(
            'Id = :messageId AND PW_Contact__c = :contactId',
            new Map<String, Object>{ 'messageId' => messageId, 'contactId' => contactId },
            1
        );
        return found.isEmpty() ? null : found[0];
    }

    /**
     * Reads the Contacts a coordinator writes to.
     */
    public inherited sharing class Contacts extends PW_Selector {
        /**
         * The Contact object.
         * @return Contact
         */
        protected override Schema.SObjectType getSObjectType() {
            return Contact.SObjectType;
        }

        /**
         * The Contact fields a reply needs.
         * @return the fields
         */
        protected override List<Schema.SObjectField> getFields() {
            return new List<Schema.SObjectField>{ Contact.Name, Contact.Email, Contact.PW_Preferred_Language__c };
        }

        /**
         * Reads one Contact the user can see.
         * @param contactId the Contact
         * @return the Contact, or null when the user cannot see it
         */
        public Contact selectOne(Id contactId) {
            List<Contact> found = (List<Contact>) selectById(new Set<Id>{ contactId });
            return found.isEmpty() ? null : found[0];
        }

        /**
         * Reads what a staff reply needs in one query: the Contact, with the message the reply
         * answers, if any, and the volunteer's messages to the org that nobody has read yet.
         * @param contactId the volunteer
         * @param messageId the message the reply answers, or null
         * @return the Contact with up to 200 of those messages, newest first, or null when the
         *     user cannot see it
         */
        public Contact selectForReply(Id contactId, Id messageId) {
            Id answered = messageId?.getSObjectType() == PW_Message__c.SObjectType ? messageId : null;
            List<Contact> found = [
                SELECT
                    Id,
                    Name,
                    Email,
                    PW_Preferred_Language__c,
                    (
                        SELECT Id, PW_Direction__c, PW_Status__c, PW_Thread_Ref__c
                        FROM PW_Messages__r
                        WHERE Id = :answered OR (PW_Direction__c = 'Inbound' AND PW_Status__c != 'Read')
                        ORDER BY PW_Sent_At__c DESC
                        LIMIT 200
                    )
                FROM Contact
                WHERE Id = :contactId
                WITH USER_MODE
            ];
            return found.isEmpty() ? null : found[0];
        }
    }
}
