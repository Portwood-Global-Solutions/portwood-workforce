/**
 * Record access for the Messaging preferences: a signed-in volunteer's own Contact, the one-click
 * links in emails, and the private calendar feed.
 *
 * Why system mode and without sharing: in small org mode the volunteer is the portal guest user,
 * and one-click links and calendar feeds are opened with no session at all. The guest user holds
 * no object permissions and no sharing (by design, see the guest-safe endpoint standards). Only
 * PW_MessagingPreferencesService calls this class. Every read is filtered by the resolved
 * identity's Contact or by the SHA-256 digest of a link or feed key the caller holds, every write
 * touches only the records those reads found, and nothing here returns records to a client: the
 * service turns them into DTOs.
 */
public without sharing class PW_MessagingPreferencesSystem {
    private static final Integer MAX_FEED_SHIFTS = 500;
    private static final Integer OLD_FEEDS_PER_STATEMENT = 200;

    /**
     * Reads a volunteer's notification preferences and calendar feed digest and date.
     * @param contactId the resolved identity's Contact
     * @return the Contact, or null when it is gone
     */
    public static Contact preferencesOf(Id contactId) {
        List<Contact> found = [
            SELECT
                Id,
                PW_Email_Opt_In__c,
                PW_Reminders_Enabled__c,
                PW_Preferred_Channel__c,
                PW_Preferred_Language__c,
                PW_Quiet_Start_Hour__c,
                PW_Quiet_End_Hour__c,
                PW_Reminder_Lead_Hours__c,
                PW_Calendar_Feed_Digest__c,
                PW_Calendar_Feed_Made_On__c
            FROM Contact
            WHERE Id = :contactId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        return found.isEmpty() ? null : found[0];
    }

    /**
     * Saves changes to the volunteer's own Contact.
     * @param person the Contact, with only the changed preference fields set
     */
    public static void saveContact(Contact person) {
        Database.update(person, AccessLevel.SYSTEM_MODE);
    }

    /**
     * Finds the volunteer whose calendar feed key has this digest.
     * @param feedDigest the SHA-256 digest of the feed key
     * @return the Contact with its Volunteer Status, or null when no feed has this digest
     */
    public static Contact contactByFeedDigest(String feedDigest) {
        List<Contact> found = [
            SELECT Id, PW_Calendar_Feed_Digest__c, PW_Volunteer_Status__c
            FROM Contact
            WHERE PW_Calendar_Feed_Digest__c = :feedDigest
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        return found.isEmpty() ? null : found[0];
    }

    /**
     * A47 migration: clears up to 200 calendar feed digests made under the old scheme (a digest with
     * no Calendar Feed Made On), so those old links answer 404. Both fields are Apex-only, so
     * scripts/migrations/a47-clear-old-calendar-feeds.apex calls this until nothing is left.
     * @return how many Contacts were cleared
     */
    public static Integer clearOldCalendarFeeds() {
        List<Contact> oldFeeds = [
            SELECT Id
            FROM Contact
            WHERE PW_Calendar_Feed_Digest__c != NULL AND PW_Calendar_Feed_Made_On__c = NULL
            WITH SYSTEM_MODE
            LIMIT :OLD_FEEDS_PER_STATEMENT
        ];
        for (Contact person : oldFeeds) {
            person.PW_Calendar_Feed_Digest__c = null;
        }
        Database.update(oldFeeds, AccessLevel.SYSTEM_MODE);
        return oldFeeds.size();
    }

    /**
     * A47 migration: how many old-scheme calendar feed digests are left.
     * @return the count
     */
    public static Integer countOldCalendarFeeds() {
        return [
            SELECT COUNT()
            FROM Contact
            WHERE PW_Calendar_Feed_Digest__c != NULL AND PW_Calendar_Feed_Made_On__c = NULL
            WITH SYSTEM_MODE
        ];
    }

    /**
     * Reads the volunteer's booked shifts that have not ended, for the calendar feed.
     * @param contactId the feed's Contact
     * @return the Assignments with their Shift, soonest first
     */
    public static List<PW_Assignment__c> upcomingAssignments(Id contactId) {
        Datetime now = Datetime.now();
        return [
            SELECT Id, PW_Shift__r.Name, PW_Shift__r.PW_Start__c, PW_Shift__r.PW_End__c, PW_Shift__r.PW_Location__r.Name
            FROM PW_Assignment__c
            WHERE
                PW_Contact__c = :contactId
                AND PW_Status__c IN ('Requested', 'Confirmed')
                AND PW_Shift__r.PW_Status__c != 'Cancelled'
                AND PW_Shift__r.PW_End__c >= :now
            WITH SYSTEM_MODE
            ORDER BY PW_Shift__r.PW_Start__c ASC, Id ASC
            LIMIT :MAX_FEED_SHIFTS
        ];
    }

    /**
     * Reads and locks the message whose one-click link has this digest, so a link is used once
     * even when it is opened twice at the same moment.
     * @param linkDigest the SHA-256 digest of the link's secret
     * @return the message, or null when no message has this digest
     */
    public static PW_Message__c lockLinkMessage(String linkDigest) {
        List<PW_Message__c> found = [
            SELECT Id, PW_Contact__c, PW_Related_Record_Id__c, PW_Link_Expires_On__c, PW_Link_Used_On__c
            FROM PW_Message__c
            WHERE PW_Link_Digest__c = :linkDigest
            WITH SYSTEM_MODE
            LIMIT 1
            FOR UPDATE
        ];
        return found.isEmpty() ? null : found[0];
    }

    /**
     * Reads the Assignment a one-click link is about, only when it is the message's Contact's.
     * @param assignmentId the related record of the message
     * @param contactId the message's Contact
     * @return the Assignment, or null
     */
    public static PW_Assignment__c assignmentOf(Id assignmentId, Id contactId) {
        List<PW_Assignment__c> found = [
            SELECT Id, PW_Status__c
            FROM PW_Assignment__c
            WHERE Id = :assignmentId AND PW_Contact__c = :contactId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        return found.isEmpty() ? null : found[0];
    }

    /**
     * Reads the Registration a one-click link is about, only when it is the message's Contact's.
     * @param registrationId the related record of the message
     * @param contactId the message's Contact
     * @return the Registration, or null
     */
    public static PW_Registration__c registrationOf(Id registrationId, Id contactId) {
        List<PW_Registration__c> found = [
            SELECT Id, PW_Status__c
            FROM PW_Registration__c
            WHERE Id = :registrationId AND PW_Registrant__c = :contactId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        return found.isEmpty() ? null : found[0];
    }

    /**
     * Saves what a one-click link changed: the link's message and the record it acted on.
     * @param records the changed records, at most one of each type
     */
    public static void saveLinkChanges(List<SObject> records) {
        Database.update(records, AccessLevel.SYSTEM_MODE);
    }
}
