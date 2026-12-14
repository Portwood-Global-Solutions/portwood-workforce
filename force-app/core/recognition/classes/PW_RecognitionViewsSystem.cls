/**
 * Record access for the portal half of the Recognition Views part: the signed-in volunteer's own
 * milestones and badges, the opt-in leaderboard, and the volunteer's own leaderboard choice.
 *
 * Why system mode and without sharing: these operations run as the portal site's guest user,
 * which holds no object permissions and no sharing by design (see the guest-safe endpoint
 * standards). The generated PW_GuestRecognitionResource resolves the session through
 * PW_IdentityResolver and checks its scope before PW_RecognitionViewsService calls this class, and
 * every method here is filtered by the resolved Contact's Id, except the leaderboard, which reads
 * only people who chose to be shown. Nothing here returns records to a client: the service copies
 * allow-listed fields into DTOs.
 */
public without sharing class PW_RecognitionViewsSystem {
    private static final Integer MAX_ROWS = 2000;
    private static final String TYPE_HOURS = 'Hours';

    /**
     * Reads the signed-in volunteer's Contact.
     * @param contactId the resolved Contact
     * @return the Contact with its lifetime hours
     * @throws PW_Exception.NotAuthorizedException when the Contact no longer exists
     */
    public static Contact person(Id contactId) {
        List<Contact> people = [
            SELECT Id, PW_Lifetime_Hours__c
            FROM Contact
            WHERE Id = :contactId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        if (people.isEmpty()) {
            throw PW_Exception.notAuthorized('The signed-in Contact no longer exists');
        }
        return people[0];
    }

    /**
     * Reads the milestones the signed-in volunteer reached, oldest first.
     * @param contactId the resolved Contact
     * @return the Volunteer Milestones with their Milestone's name, type, and threshold
     */
    public static List<PW_Volunteer_Milestone__c> myMilestones(Id contactId) {
        return [
            SELECT
                Id,
                PW_Milestone__c,
                PW_Milestone__r.Name,
                PW_Milestone__r.PW_Milestone_Type__c,
                PW_Milestone__r.PW_Threshold__c,
                PW_Reached_On__c
            FROM PW_Volunteer_Milestone__c
            WHERE PW_Contact__c = :contactId AND PW_Milestone__c != NULL
            WITH SYSTEM_MODE
            ORDER BY PW_Reached_On__c ASC NULLS LAST, Id ASC
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * Reads the badges the signed-in volunteer earned that are shown on the portal, oldest first.
     * @param contactId the resolved Contact
     * @return the Volunteer Badges with their Badge's name, description, and icon
     */
    public static List<PW_Volunteer_Badge__c> myBadges(Id contactId) {
        return [
            SELECT
                Id,
                PW_Badge__c,
                PW_Badge__r.Name,
                PW_Badge__r.PW_Description__c,
                PW_Badge__r.PW_Icon_Name__c,
                PW_Earned_On__c
            FROM PW_Volunteer_Badge__c
            WHERE PW_Contact__c = :contactId AND PW_Badge__r.PW_Show_On_Portal__c = TRUE
            WITH SYSTEM_MODE
            ORDER BY PW_Earned_On__c ASC NULLS LAST, Id ASC
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * Reads the active hours milestones, lowest first, to find the volunteer's next one.
     * @return the milestones
     */
    public static List<PW_Milestone__c> hoursMilestones() {
        return [
            SELECT Id, Name, PW_Threshold__c
            FROM PW_Milestone__c
            WHERE PW_Milestone_Type__c = :TYPE_HOURS AND PW_Active__c = TRUE AND PW_Threshold__c > 0
            WITH SYSTEM_MODE
            ORDER BY PW_Threshold__c ASC, Id ASC
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * The leaderboard ranked by hours this year: people who chose to be shown, first name and last
     * initial only, with no record Id.
     * @param me the signed-in volunteer's Contact, marked isMe
     * @param size the most people to list
     * @return the entries, best first
     */
    public static List<PW_LeaderboardEntryDto> leaderboardThisYear(Id me, Integer size) {
        return entries(leadersThisYear(size), Contact.PW_Hours_This_Year__c, me);
    }

    /**
     * The leaderboard ranked by lifetime hours, with the same allow-listed fields.
     * @param me the signed-in volunteer's Contact, marked isMe
     * @param size the most people to list
     * @return the entries, best first
     */
    public static List<PW_LeaderboardEntryDto> leaderboardAllTime(Id me, Integer size) {
        return entries(leadersAllTime(size), Contact.PW_Lifetime_Hours__c, me);
    }

    /**
     * First name and last initial, such as "Ana R.".
     * @param firstName the first name, or null
     * @param lastName the last name
     * @return the short name
     */
    @TestVisible
    private static String displayName(String firstName, String lastName) {
        List<String> parts = new List<String>();
        if (String.isNotBlank(firstName)) {
            parts.add(firstName.trim());
        }
        if (String.isNotBlank(lastName)) {
            parts.add(lastName.trim().left(1).toUpperCase() + '.');
        }
        return String.join(parts, ' ');
    }

    // Copies only the allow-listed fields of each leader; equal hours share a rank.
    private static List<PW_LeaderboardEntryDto> entries(List<Contact> leaders, Schema.SObjectField hoursField, Id me) {
        Map<Id, Integer> badges = badgeCounts(new Map<Id, Contact>(leaders).keySet());
        List<PW_LeaderboardEntryDto> result = new List<PW_LeaderboardEntryDto>();
        PW_LeaderboardEntryDto previous = new PW_LeaderboardEntryDto();
        for (Contact person : leaders) {
            PW_LeaderboardEntryDto entry = new PW_LeaderboardEntryDto();
            entry.hours = (Decimal) person.get(hoursField);
            entry.rank = previous.hours == entry.hours ? previous.rank : result.size() + 1;
            entry.displayName = displayName(person.FirstName, person.LastName);
            entry.badges = badges.get(person.Id);
            entry.isMe = person.Id == me;
            result.add(entry);
            previous = entry;
        }
        return result;
    }

    /**
     * Reads the people who chose to be shown on the leaderboard, most hours this year first.
     * @param maxRows the most people to read
     * @return the Contacts with their names and both hour totals
     */
    private static List<Contact> leadersThisYear(Integer maxRows) {
        return [
            SELECT Id, FirstName, LastName, PW_Lifetime_Hours__c, PW_Hours_This_Year__c
            FROM Contact
            WHERE PW_Leaderboard_Opt_In__c = TRUE AND PW_Hours_This_Year__c > 0
            WITH SYSTEM_MODE
            ORDER BY PW_Hours_This_Year__c DESC, Id ASC
            LIMIT :maxRows
        ];
    }

    /**
     * Reads the people who chose to be shown on the leaderboard, most lifetime hours first.
     * @param maxRows the most people to read
     * @return the Contacts with their names and both hour totals
     */
    private static List<Contact> leadersAllTime(Integer maxRows) {
        return [
            SELECT Id, FirstName, LastName, PW_Hours_This_Year__c, PW_Lifetime_Hours__c
            FROM Contact
            WHERE PW_Lifetime_Hours__c > 0 AND PW_Leaderboard_Opt_In__c = TRUE
            WITH SYSTEM_MODE
            ORDER BY PW_Lifetime_Hours__c DESC, Id ASC
            LIMIT :maxRows
        ];
    }

    /**
     * Counts each leader's badges in one query.
     * @param contactIds the leaders
     * @return badge count by Contact Id, 0 for people with none
     */
    private static Map<Id, Integer> badgeCounts(Set<Id> contactIds) {
        Map<Id, Integer> counts = new Map<Id, Integer>();
        for (Id contactId : contactIds) {
            counts.put(contactId, 0);
        }
        for (AggregateResult row : [
            SELECT PW_Contact__c person, COUNT(Id) total
            FROM PW_Volunteer_Badge__c
            WHERE PW_Contact__c IN :contactIds
            WITH SYSTEM_MODE
            GROUP BY PW_Contact__c
            LIMIT :MAX_ROWS
        ]) {
            counts.put((Id) row.get('person'), (Integer) row.get('total'));
        }
        return counts;
    }

    /**
     * Shows the signed-in volunteer on the leaderboard. Changes their own Contact only.
     * @param contactId the resolved Contact
     */
    public static void showOnLeaderboard(Id contactId) {
        Database.update(new Contact(Id = contactId, PW_Leaderboard_Opt_In__c = true), AccessLevel.SYSTEM_MODE);
    }

    /**
     * Hides the signed-in volunteer from the leaderboard. Changes their own Contact only.
     * @param contactId the resolved Contact
     */
    public static void hideFromLeaderboard(Id contactId) {
        Database.update(new Contact(Id = contactId, PW_Leaderboard_Opt_In__c = false), AccessLevel.SYSTEM_MODE);
    }
}
