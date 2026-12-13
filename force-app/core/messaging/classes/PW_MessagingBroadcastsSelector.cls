/**
 * Every query of the Broadcasts part of Messaging: who an audience reaches, held Bulk Sends, and
 * the bookings whose reminder time has come. Each query binds its values and runs as the running
 * user (object, field, and sharing rules all apply).
 */
public inherited sharing class PW_MessagingBroadcastsSelector {
    /** Status of a Bulk Send that is held and can still be stopped. */
    public static final String BULK_SCHEDULED = 'Scheduled';
    /** Status of a Message that has not gone out yet. */
    public static final String MESSAGE_QUEUED = 'Queued';
    private static final Integer SUBJECT_MAX_LENGTH = 255;
    private static final Integer BODY_MAX_LENGTH = 32768;
    /** A bulk send to a roster, which reaches everyone on it who can get email. */
    public static final String KIND_OPERATIONAL = 'Operational';
    /** A bulk send that reaches only people who opted in to news email. */
    public static final String KIND_NEWS = 'News';
    /** Audiences that are a roster: a bulk message to them is operational, not news. */
    public static final Set<String> ROSTER_KINDS = new Set<String>{ 'Shift', 'Event', 'Role', 'Program' };

    private static final String CONTACT_FIELDS = 'SELECT Id, Name, Email, HasOptedOutOfEmail, PW_Email_Opt_In__c, PW_Preferred_Channel__c FROM Contact WHERE ';
    private static final String BOOKED_ON = 'Id IN (SELECT PW_Contact__c FROM PW_Assignment__c WHERE PW_Status__c IN :booked AND ';
    private static final Map<String, String> AUDIENCE_BY_KIND = new Map<String, String>{
        'Shift' => BOOKED_ON + 'PW_Shift__c = :recordId)',
        'Role' => BOOKED_ON + 'PW_Shift__r.PW_Role__c = :recordId AND PW_Shift__r.PW_Start__c >= :now)',
        'Program' => BOOKED_ON +
        'PW_Shift__r.PW_Role__r.PW_Program__c = :recordId AND PW_Shift__r.PW_Start__c >= :now)',
        'Event' => 'Id IN (SELECT PW_Registrant__c FROM PW_Registration__c WHERE PW_Event__c = :recordId' +
        ' AND PW_Status__c IN :registered)',
        'NoShiftInDays' => 'PW_Volunteer_Status__c = :active AND Id NOT IN (SELECT PW_Contact__c FROM PW_Assignment__c' +
        ' WHERE PW_Status__c IN :worked AND PW_Shift__r.PW_Start__c >= :since)',
        'Contacts' => 'Id IN :contactIds'
    };
    private static final List<String> BOOKED = new List<String>{ 'Requested', 'Confirmed', 'Checked In' };
    private static final List<String> WORKED = new List<String>{ 'Confirmed', 'Checked In', 'Completed' };
    private static final List<String> REGISTERED = new List<String>{ 'Registered' };
    private static final Integer MOST_PENDING = 200;
    private static final Integer MOST_DAYS = 3650;
    private static final Map<String, Schema.SObjectType> RECORD_TYPE_BY_KIND = new Map<String, Schema.SObjectType>{
        'Shift' => PW_Shift__c.SObjectType,
        'Role' => PW_Role__c.SObjectType,
        'Program' => PW_Program__c.SObjectType,
        'Event' => PW_Event__c.SObjectType
    };

    /**
     * Refuses an audience that is not complete: an unknown kind, a record of the wrong kind, days
     * outside 1 to 3650, or an empty or too long list of people. The Tag audience waits for a tag
     * model (MSG-010), so it is refused too.
     * @param query the audience
     * @param maxPeople the most people a list may name
     * @throws PW_Exception PW_Error_Validation
     */
    public static void checkAudience(PW_AudienceQueryDto query, Integer maxPeople) {
        String kind = query?.kind;
        Boolean complete = AUDIENCE_BY_KIND.containsKey(kind ?? '');
        Schema.SObjectType expected = RECORD_TYPE_BY_KIND.get(kind ?? '');
        complete = complete && (expected == null || query.recordId?.getSObjectType() == expected);
        complete = complete && (kind != 'NoShiftInDays' || ((query.days ?? 0) > 0 && query.days <= MOST_DAYS));
        complete = complete && (kind != 'Contacts' || allContacts(query.contactIds, maxPeople));
        if (!complete) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'The audience is not complete');
        }
    }

    /**
     * Whether a person with an email address is skipped by choice: Email Opt Out, Preferred
     * Channel Portal Only, or, for news, no News Email Opt-In.
     * @param person the Contact, with its email choices
     * @param bulkKind Operational or News
     * @return true when the person does not get it
     */
    public static Boolean skips(Contact person, String bulkKind) {
        return person.HasOptedOutOfEmail ||
            person.PW_Preferred_Channel__c == 'Portal Only' ||
            (bulkKind == KIND_NEWS && !person.PW_Email_Opt_In__c);
    }

    /**
     * The words of a bulk message, after checking its subject and length.
     * @param draft the Message volunteers wizard's answers
     * @return the message as plain words
     * @throws PW_Exception PW_Error_Msg_Empty_Message without a subject or words, or
     *     PW_Error_Validation when the subject or message is too long
     */
    public static String checkedWords(PW_MessageDraftDto draft) {
        String words = draft?.bodyHtml?.stripHtmlTags()?.trim();
        if (String.isBlank(draft?.subject) || String.isBlank(words)) {
            throw PW_Exception.validation(
                PW_MessagingBroadcastsService.LABEL_EMPTY_MESSAGE,
                'A bulk message needs a subject and words'
            );
        }
        if (draft.subject.length() > SUBJECT_MAX_LENGTH || draft.bodyHtml.length() > BODY_MAX_LENGTH) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'The subject or message is too long');
        }
        return words;
    }

    /**
     * The kind of a bulk send: the one chosen, else Operational for a roster and News otherwise.
     * @param query the audience
     * @param chosen the kind the coordinator chose, or blank
     * @return Operational or News
     * @throws PW_Exception PW_Error_Validation for another kind, or Operational beyond a roster
     */
    public static String kindFor(PW_AudienceQueryDto query, String chosen) {
        Boolean roster = ROSTER_KINDS.contains(query?.kind ?? '');
        String kind = String.isBlank(chosen) ? (roster ? KIND_OPERATIONAL : KIND_NEWS) : chosen;
        if (kind != KIND_NEWS && (kind != KIND_OPERATIONAL || !roster)) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'Operational is only for a roster');
        }
        return kind;
    }

    private static Boolean allContacts(List<Id> contactIds, Integer maxPeople) {
        if (contactIds == null || contactIds.isEmpty() || contactIds.size() > maxPeople) {
            return false;
        }
        for (Id candidate : contactIds) {
            if (candidate?.getSObjectType() != Contact.SObjectType) {
                return false;
            }
        }
        return true;
    }

    /**
     * The people an audience reaches, by name.
     * @param query the audience, already checked
     * @param now the current time, for upcoming shifts and days without a shift
     * @param maxRows the most people to read
     * @return the Contacts the running user can see, with their email choices
     */
    public List<Contact> selectAudience(PW_AudienceQueryDto query, Datetime now, Integer maxRows) {
        Map<String, Object> binds = new Map<String, Object>{
            'recordId' => query.recordId,
            'contactIds' => query.contactIds ?? new List<Id>(),
            'since' => now.addDays(-(query.days ?? 0)),
            'now' => now,
            'booked' => BOOKED,
            'worked' => WORKED,
            'registered' => REGISTERED,
            'active' => 'Active',
            'maxRows' => maxRows
        };
        String soql = CONTACT_FIELDS + AUDIENCE_BY_KIND.get(query.kind) + ' ORDER BY Name ASC, Id ASC LIMIT :maxRows';
        return (List<Contact>) Database.queryWithBinds(soql, binds, AccessLevel.USER_MODE);
    }

    /**
     * Bulk Sends that are held and can still be stopped, soonest first.
     * @return the held Bulk Sends the running user can see
     */
    public List<PW_Broadcast__c> selectPending() {
        return [
            SELECT Id, PW_Subject__c, PW_Kind__c, PW_Recipient_Count__c, PW_Send_At__c, CreatedBy.Name
            FROM PW_Broadcast__c
            WHERE PW_Status__c = :BULK_SCHEDULED
            WITH USER_MODE
            ORDER BY PW_Send_At__c ASC, Id ASC
            LIMIT :MOST_PENDING
        ];
    }

    /**
     * One Bulk Send with its Messages that have not gone out.
     * @param bulkSendId the Bulk Send
     * @return the Bulk Send, or null when the running user cannot see it
     */
    public PW_Broadcast__c selectWithQueued(Id bulkSendId) {
        List<PW_Broadcast__c> found = [
            SELECT Id, PW_Status__c, (SELECT Id FROM PW_Messages__r WHERE PW_Status__c = :MESSAGE_QUEUED)
            FROM PW_Broadcast__c
            WHERE Id = :bulkSendId
            WITH USER_MODE
            LIMIT 1
        ];
        return found.isEmpty() ? null : found[0];
    }

    /**
     * Confirmed bookings on shifts that start between two times, for people with Shift Reminders
     * on, that have not had both reminders.
     * @param asOf the earliest start
     * @param horizon the latest start
     * @param maxRows the most bookings to read
     * @return the bookings, soonest shift first
     */
    public List<PW_Assignment__c> selectDueAssignments(Datetime asOf, Datetime horizon, Integer maxRows) {
        return [
            SELECT
                Id,
                PW_Contact__c,
                PW_Reminders_Sent__c,
                PW_Contact__r.PW_Reminder_Lead_Hours__c,
                PW_Shift__r.Name,
                PW_Shift__r.PW_Start__c,
                PW_Shift__r.PW_Location__r.Name
            FROM PW_Assignment__c
            WHERE
                PW_Status__c = 'Confirmed'
                AND PW_Shift__r.PW_Start__c > :asOf
                AND PW_Shift__r.PW_Start__c <= :horizon
                AND PW_Contact__r.PW_Reminders_Enabled__c = TRUE
                AND (PW_Reminders_Sent__c = NULL
                OR PW_Reminders_Sent__c < 2)
            WITH USER_MODE
            ORDER BY PW_Shift__r.PW_Start__c ASC, Id ASC
            LIMIT :maxRows
        ];
    }

    /**
     * Registrations for events that start between two times, for people with Shift Reminders on,
     * that have not had both reminders.
     * @param asOf the earliest start
     * @param horizon the latest start
     * @param maxRows the most registrations to read
     * @return the registrations, soonest event first
     */
    public List<PW_Registration__c> selectDueRegistrations(Datetime asOf, Datetime horizon, Integer maxRows) {
        return [
            SELECT
                Id,
                PW_Registrant__c,
                PW_Reminders_Sent__c,
                PW_Registrant__r.PW_Reminder_Lead_Hours__c,
                PW_Event__r.Name,
                PW_Event__r.PW_Start__c,
                PW_Event__r.PW_Location__r.Name
            FROM PW_Registration__c
            WHERE
                PW_Status__c IN :REGISTERED
                AND PW_Event__r.PW_Start__c > :asOf
                AND PW_Event__r.PW_Start__c <= :horizon
                AND PW_Registrant__r.PW_Reminders_Enabled__c = TRUE
                AND (PW_Reminders_Sent__c = NULL
                OR PW_Reminders_Sent__c < 2)
            WITH USER_MODE
            ORDER BY PW_Event__r.PW_Start__c ASC, Id ASC
            LIMIT :maxRows
        ];
    }
}
