/**
 * The private calendar feed part of PW_MessagingPreferencesService (A47): making, reading, and
 * turning off a volunteer's feed link, and serving the feed to calendar apps by its key.
 *
 * The key is 32 random bytes (Crypto.generateAesKey(256) through PW_Digest.randomUrlValue()),
 * written as 43 unpadded base64url characters. Only its SHA-256 (Calendar Feed Digest) and the day
 * it was made (Calendar Feed Made On) are stored, so a new link stops the old one at once and
 * turning the feed off clears both. Every read and write goes through PW_MessagingPreferencesSystem;
 * the service has already resolved the signed-in Contact for the link operations.
 */
public with sharing class PW_MessagingPreferencesFeed {
    private static final String FEED_EXTENSION = '.ics';
    private static final Set<String> FEED_CLOSED_STATUSES = new Set<String>{ 'Inactive', 'Do Not Place' };

    /**
     * Whether a volunteer's link is on and the day it was made. The link itself is never shown.
     * @param person the volunteer's Contact with its feed fields
     * @return feedOn and createdOn, with feedPath null
     */
    public static PW_CalendarFeedLinkDto status(Contact person) {
        PW_CalendarFeedLinkDto link = new PW_CalendarFeedLinkDto();
        link.feedOn = String.isNotBlank(person.PW_Calendar_Feed_Digest__c);
        link.createdOn = link.feedOn ? person.PW_Calendar_Feed_Made_On__c : null;
        return link;
    }

    /**
     * Makes a new random key, saves only its digest and today's date, and answers the link once, as
     * feedPath (A57): the site serves Apex REST only under its API path, which only the portal page
     * knows (SFDC_ENV.apiPath), so the page puts the site's address and API path in front of it.
     * @param contactId the signed-in volunteer
     * @return the new link
     */
    public static PW_CalendarFeedLinkDto newLink(Id contactId) {
        String feedKey = PW_Digest.randomUrlValue();
        Date today = Date.today();
        PW_MessagingPreferencesSystem.saveContact(
            new Contact(
                Id = contactId,
                PW_Calendar_Feed_Digest__c = PW_Digest.sha256Hex(feedKey),
                PW_Calendar_Feed_Made_On__c = today
            )
        );
        PW_CalendarFeedLinkDto link = new PW_CalendarFeedLinkDto();
        link.feedOn = true;
        link.createdOn = today;
        link.feedPath = PW_MessagingPreferencesService.FEED_PATH + feedKey + FEED_EXTENSION;
        return link;
    }

    /**
     * Clears the link's digest and date. A link that is already off saves nothing.
     * @param person the volunteer's Contact with its feed fields
     * @return feedOn false
     */
    public static PW_CalendarFeedLinkDto turnOff(Contact person) {
        if (person.PW_Calendar_Feed_Digest__c != null || person.PW_Calendar_Feed_Made_On__c != null) {
            PW_MessagingPreferencesSystem.saveContact(
                new Contact(Id = person.Id, PW_Calendar_Feed_Digest__c = null, PW_Calendar_Feed_Made_On__c = null)
            );
        }
        PW_CalendarFeedLinkDto link = new PW_CalendarFeedLinkDto();
        link.feedOn = false;
        return link;
    }

    /**
     * The ICS text for a feed key. A key of the wrong shape answers 404 without any Contact query;
     * an unknown key, or one whose volunteer is Inactive or Do Not Place, answers the same 404.
     * Every 404 counts toward the network's miss limit, and a network over that limit is refused
     * even with a real key.
     * @param feedKey the key from the feed link, with or without the .ics ending
     * @return the ICS text
     */
    public static String render(String feedKey) {
        String missKey = 'feed:miss:ip:' + PW_SourceNetwork.subject(null);
        String key = feedKey?.removeEndIgnoreCase(FEED_EXTENSION);
        Contact person = PW_Digest.isUrlValue(key) ? feedOwner(PW_Digest.sha256Hex(key)) : null;
        if (person == null) {
            PW_RateLimiter.check(
                missKey,
                PW_MessagingPreferencesService.FEED_MISSES_PER_NETWORK,
                PW_MessagingPreferencesService.WINDOW_SECONDS
            );
            throw new PW_Exception('Unknown calendar feed key').withLabelKey('PW_Error_Not_Found');
        }
        Map<String, Boolean> allowed = PW_RateLimiter.tryAcquire(
            new List<PW_RateLimiter.Rule>{
                new PW_RateLimiter.Rule(
                    'feed:key:' + person.PW_Calendar_Feed_Digest__c,
                    PW_MessagingPreferencesService.FEED_PER_KEY,
                    PW_MessagingPreferencesService.WINDOW_SECONDS
                ),
                new PW_RateLimiter.Rule(
                        missKey,
                        PW_MessagingPreferencesService.FEED_MISSES_PER_NETWORK,
                        PW_MessagingPreferencesService.WINDOW_SECONDS
                    )
                    .countNothing()
            }
        );
        if (allowed.values().contains(false)) {
            throw PW_Exception.rateLimited('Rate limit reached');
        }
        return new CalendarFeed().render(PW_MessagingPreferencesSystem.upcomingAssignments(person.Id));
    }

    // The Contact whose feed digest this is, when its feed may be served: the lookup uses the
    // digest's unique index, and the stored digest is compared again in constant time.
    private static Contact feedOwner(String digest) {
        Contact person = PW_MessagingPreferencesSystem.contactByFeedDigest(digest);
        Boolean servable =
            person != null &&
            PW_Digest.constantTimeEquals(person.PW_Calendar_Feed_Digest__c, digest) &&
            !FEED_CLOSED_STATUSES.contains(person.PW_Volunteer_Status__c);
        return servable ? person : null;
    }

    /**
     * The ICS text calendar apps read: one VEVENT per upcoming booked shift, times in UTC, with only
     * a UID, the times, the shift's name, and its location's name.
     */
    private class CalendarFeed {
        private final List<String> lines = new List<String>();

        /**
         * Builds the calendar.
         * @param assignments the volunteer's upcoming Assignments with their Shift
         * @return the ICS text
         */
        String render(List<PW_Assignment__c> assignments) {
            String stamp = utc(Datetime.now());
            lines.addAll(
                new List<String>{
                    'BEGIN:VCALENDAR',
                    'VERSION:2.0',
                    'PRODID:-//Portwood Workforce//EN',
                    'CALSCALE:GREGORIAN',
                    'METHOD:PUBLISH'
                }
            );
            for (PW_Assignment__c assignment : assignments) {
                lines.addAll(
                    new List<String>{
                        'BEGIN:VEVENT',
                        'UID:' +
                        assignment.Id +
                        '@portwood',
                        'DTSTAMP:' + stamp,
                        'DTSTART:' + utc(assignment.PW_Shift__r.PW_Start__c),
                        'DTEND:' + utc(assignment.PW_Shift__r.PW_End__c ?? assignment.PW_Shift__r.PW_Start__c),
                        'SUMMARY:' + text(assignment.PW_Shift__r.Name),
                        'LOCATION:' + text(assignment.PW_Shift__r.PW_Location__r?.Name),
                        'END:VEVENT'
                    }
                );
            }
            lines.add('END:VCALENDAR');
            return String.join(lines, '\r\n') + '\r\n';
        }

        private String utc(Datetime value) {
            return value.formatGmt('yyyyMMdd\'T\'HHmmss\'Z\'');
        }

        private String text(String value) {
            return (value ?? '')
                .replace('\\', '\\\\')
                .replace(';', '\\;')
                .replace(',', '\\,')
                .replace('\r', '')
                .replace('\n', '\\n');
        }
    }
}
