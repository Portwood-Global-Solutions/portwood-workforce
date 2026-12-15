/**
 * The Preferences part of the Messaging service: how a volunteer wants to hear from the org, the
 * one-click links in emails, and the volunteer's private calendar feed.
 *
 * Signed-in operations get an identity already resolved by PW_GuestMessagingResource; one-click
 * links and calendar feeds carry their own secret instead of a session. Either way every read and
 * write goes through PW_MessagingPreferencesSystem, limited to that identity's Contact or to the
 * records the secret's digest names. Secrets are never stored: only their SHA-256 digests.
 *
 * One-click link format: the sender makes a secret with PW_Digest.randomUrlValue(), stores
 * linkDigest(secret) in the Message's Link Digest and an expiry in Link Expires On, and puts
 * oneClickKey(secret, action) in each link. The Message's Related Record ID names the Assignment
 * or Registration that Confirm and Cancel act on.
 */
public with sharing class PW_MessagingPreferencesService implements PW_IMessagingPreferencesService {
    /** The portal page that opens a one-click link; the key follows it after the #, so no server logs it. */
    public static final String ONE_CLICK_PATH = '/#/one-click/';
    /** The calendar feed's path under the site's API path; newMyCalendarFeed answers it with the key. */
    public static final String FEED_PATH = '/services/apexrest/portwood/v1/calendar/';
    /** One-click tries one network may make in one window. */
    public static final Integer ONE_CLICK_PER_NETWORK = 30;
    /** Feed requests for one feed key in one window. */
    public static final Integer FEED_PER_KEY = 60;
    /** Feed requests with unknown keys one network may make in one window. */
    public static final Integer FEED_MISSES_PER_NETWORK = 20;
    /** The rate-limit window for one-click links and feeds, in seconds. */
    public static final Integer WINDOW_SECONDS = 3600;

    private static final Map<String, String> ACTION_BY_CODE = new Map<String, String>{
        'c' => 'Confirm',
        'x' => 'Cancel',
        'u' => 'Unsubscribe'
    };
    private static final Set<String> CHANNELS = new Set<String>{ 'Email', 'Portal Only' };
    private static final Set<String> LANGUAGES = new Set<String>{ 'en_US', 'es' };

    /**
     * The signed-in volunteer's notification preferences.
     * @param identity the resolved portal identity
     * @return the preferences
     */
    public PW_NotificationPreferencesDto getMyPreferences(PW_Identity identity) {
        Contact person = PW_MessagingPreferencesSystem.preferencesOf(requireSelf(identity));
        if (person == null) {
            throw PW_Exception.notAuthorized('The identity\'s Contact is gone');
        }
        return toPreferences(person);
    }

    /**
     * Saves the signed-in volunteer's notification preferences on their own Contact.
     * @param identity the resolved portal identity
     * @param preferences the new preferences
     * @return the saved preferences
     */
    public PW_NotificationPreferencesDto saveMyPreferences(
        PW_Identity identity,
        PW_NotificationPreferencesDto preferences
    ) {
        Id contactId = requireSelf(identity);
        validate(preferences);
        PW_MessagingPreferencesSystem.saveContact(
            new Contact(
                Id = contactId,
                PW_Email_Opt_In__c = preferences.emailOptIn,
                PW_Reminders_Enabled__c = preferences.remindersOn,
                PW_Preferred_Channel__c = preferences.preferredChannel,
                PW_Preferred_Language__c = preferences.preferredLanguage,
                PW_Quiet_Start_Hour__c = preferences.quietHoursStart,
                PW_Quiet_End_Hour__c = preferences.quietHoursEnd,
                PW_Reminder_Lead_Hours__c = preferences.reminderLeadHours
            )
        );
        return preferences;
    }

    /**
     * Whether the signed-in volunteer's private calendar link is on, and the day it was made. Only
     * the key's digest is stored, so the link itself is never shown again here.
     * @param identity the resolved portal identity
     * @return feedOn and createdOn, with feedPath null
     */
    public PW_CalendarFeedLinkDto getMyCalendarFeed(PW_Identity identity) {
        return PW_MessagingPreferencesFeed.status(requireContact(requireSelf(identity)));
    }

    /**
     * Makes the signed-in volunteer a new private calendar link and shows it this once; any earlier
     * link stops at once.
     * @param identity the resolved portal identity
     * @return the new link
     */
    public PW_CalendarFeedLinkDto newMyCalendarFeed(PW_Identity identity) {
        return PW_MessagingPreferencesFeed.newLink(requireContact(requireSelf(identity)).Id);
    }

    /**
     * Turns off the signed-in volunteer's private calendar link. A link that is already off saves
     * nothing.
     * @param identity the resolved portal identity
     * @return feedOn false
     */
    public PW_CalendarFeedLinkDto turnOffMyCalendarFeed(PW_Identity identity) {
        return PW_MessagingPreferencesFeed.turnOff(requireContact(requireSelf(identity)));
    }

    /**
     * Confirms, cancels, or unsubscribes from a single-use link in an email.
     * @param actionKey the key from the link
     * @return what the link did
     */
    public PW_OneClickResultDto applyOneClick(String actionKey) {
        PW_RateLimiter.check('oneclick:ip:' + PW_SourceNetwork.subject(null), ONE_CLICK_PER_NETWORK, WINDOW_SECONDS);
        String action = ACTION_BY_CODE.get(actionKey?.substringAfterLast('.'));
        PW_Message__c message = action == null ||
            actionKey.length() > 64
            ? null
            : PW_MessagingPreferencesSystem.lockLinkMessage(linkDigest(actionKey.substringBeforeLast('.')));
        if (
            message == null ||
            message.PW_Link_Used_On__c != null ||
            !(message.PW_Link_Expires_On__c > Datetime.now())
        ) {
            throw PW_Exception.validation('PW_Error_Msg_Link_Used', 'The link is unknown, used, or expired');
        }
        message.PW_Link_Used_On__c = Datetime.now();
        OneClick click = new OneClick(message, action);
        PW_MessagingPreferencesSystem.saveLinkChanges(click.apply());
        click.cancelBooking();
        return click.result();
    }

    /**
     * The ICS text of one volunteer's upcoming shifts, for calendar apps that hold the feed key.
     * @param feedKey the key from the feed link, with or without the .ics ending
     * @return the ICS text
     */
    public String renderCalendarFeed(String feedKey) {
        return PW_MessagingPreferencesFeed.render(feedKey);
    }

    /**
     * The preferences of the volunteers a staff user can see, for staff screens.
     * @param contactIds the volunteers
     * @return each visible volunteer's preferences, by Contact
     */
    public Map<Id, PW_NotificationPreferencesDto> preferencesOf(Set<Id> contactIds) {
        Map<Id, PW_NotificationPreferencesDto> byContact = new Map<Id, PW_NotificationPreferencesDto>();
        for (Contact person : new PW_MessagingPreferencesSelector().selectPreferences(contactIds)) {
            byContact.put(person.Id, toPreferences(person));
        }
        return byContact;
    }

    /**
     * The key a one-click link carries for one action.
     * @param secret the link's secret, from PW_Digest.randomUrlValue()
     * @param action Confirm, Cancel, or Unsubscribe
     * @return the key
     */
    public static String oneClickKey(String secret, String action) {
        for (String code : ACTION_BY_CODE.keySet()) {
            if (ACTION_BY_CODE.get(code) == action) {
                return secret + '.' + code;
            }
        }
        throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'Unknown one-click action');
    }

    /**
     * The address a one-click link opens: the portal page with the key after the #.
     * @param portalUrl the portal's address, from PW_PortalAddress.baseUrl()
     * @param secret the link's secret, from PW_Digest.randomUrlValue()
     * @param action Confirm, Cancel, or Unsubscribe
     * @return the address
     */
    public static String oneClickLink(String portalUrl, String secret, String action) {
        return portalUrl.removeEnd('/') + ONE_CLICK_PATH + oneClickKey(secret, action);
    }

    /**
     * The digest saved in a Message's Link Digest for a one-click link's secret.
     * @param secret the link's secret
     * @return the SHA-256 digest
     */
    public static String linkDigest(String secret) {
        return PW_Digest.sha256Hex(secret);
    }

    private static Contact requireContact(Id contactId) {
        Contact person = PW_MessagingPreferencesSystem.preferencesOf(contactId);
        if (person == null) {
            throw PW_Exception.notAuthorized('The identity\'s Contact is gone');
        }
        return person;
    }

    private static Id requireSelf(PW_Identity identity) {
        if (identity == null || !identity.hasScope(PW_Identity.SCOPE_SELF)) {
            throw PW_Exception.notAuthorized('Preferences need a signed-in volunteer');
        }
        return identity.contactId;
    }

    private static void validate(PW_NotificationPreferencesDto preferences) {
        Boolean valid =
            preferences != null &&
            preferences.emailOptIn != null &&
            preferences.remindersOn != null &&
            CHANNELS.contains(preferences.preferredChannel) &&
            LANGUAGES.contains(preferences.preferredLanguage) &&
            isBetween(preferences.quietHoursStart, 0, 23) &&
            isBetween(preferences.quietHoursEnd, 0, 23) &&
            isBetween(preferences.reminderLeadHours, 1, 168);
        if (!valid) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'A preference is missing or out of range');
        }
    }

    private static Boolean isBetween(Integer value, Integer low, Integer high) {
        return value == null || (value >= low && value <= high);
    }

    private static PW_NotificationPreferencesDto toPreferences(Contact person) {
        PW_NotificationPreferencesDto preferences = new PW_NotificationPreferencesDto();
        preferences.emailOptIn = person.PW_Email_Opt_In__c;
        preferences.remindersOn = person.PW_Reminders_Enabled__c;
        preferences.preferredChannel = person.PW_Preferred_Channel__c;
        preferences.preferredLanguage = person.PW_Preferred_Language__c;
        preferences.quietHoursStart = person.PW_Quiet_Start_Hour__c?.intValue();
        preferences.quietHoursEnd = person.PW_Quiet_End_Hour__c?.intValue();
        preferences.reminderLeadHours = person.PW_Reminder_Lead_Hours__c?.intValue();
        return preferences;
    }

    /**
     * What one use of a one-click link changes. Confirm and Cancel act on the Assignment or
     * Registration the message is about, only when it is the message's Contact's; Unsubscribe
     * turns off news email for that Contact.
     */
    private class OneClick {
        private final PW_Message__c message;
        private final String action;
        private Boolean done = false;
        private Id bookingToCancel;

        /**
         * Starts one use of a link.
         * @param message the link's message, already marked used
         * @param action Confirm, Cancel, or Unsubscribe
         */
        OneClick(PW_Message__c message, String action) {
            this.message = message;
            this.action = action;
        }

        /**
         * Works out the changes.
         * @return the records to save: the message and what the link acted on
         */
        List<SObject> apply() {
            List<SObject> changes = new List<SObject>{ message };
            SObject target = action == 'Unsubscribe' ? unsubscribe() : changeRelated();
            if (target != null) {
                changes.add(target);
            }
            return changes;
        }

        /**
         * The allow-listed answer.
         * @return what the link did
         */
        PW_OneClickResultDto result() {
            PW_OneClickResultDto result = new PW_OneClickResultDto();
            result.action = action;
            result.done = done;
            result.messageKey = 'myMessages.oneClick.' + action.toLowerCase() + (done ? '.done' : '.notPossible');
            return result;
        }

        private SObject unsubscribe() {
            done = true;
            return new Contact(Id = message.PW_Contact__c, PW_Email_Opt_In__c = false);
        }

        private SObject changeRelated() {
            Id relatedId = Id.valueOf(message.PW_Related_Record_Id__c ?? message.Id);
            Schema.SObjectType relatedType = relatedId.getSObjectType();
            if (relatedType == PW_Assignment__c.SObjectType) {
                return changeAssignment(PW_MessagingPreferencesSystem.assignmentOf(relatedId, message.PW_Contact__c));
            }
            if (relatedType == PW_Registration__c.SObjectType) {
                return changeRegistration(
                    PW_MessagingPreferencesSystem.registrationOf(relatedId, message.PW_Contact__c)
                );
            }
            return null;
        }

        private SObject changeAssignment(PW_Assignment__c assignment) {
            String status = assignment?.PW_Status__c;
            if (action == 'Confirm' && (status == 'Requested' || status == 'Confirmed')) {
                done = true;
                return new PW_Assignment__c(Id = assignment.Id, PW_Status__c = 'Confirmed');
            }
            if (action == 'Cancel' && (status == 'Requested' || status == 'Confirmed' || status == 'Waitlisted')) {
                // Cancelled after the link is saved as used, through the Assignment service.
                done = true;
                bookingToCancel = assignment.Id;
            }
            return null;
        }

        /**
         * Cancels a shift booking the way any other cancel does (A21): the usual cancel email and
         * the open spot handed to the waitlist. The guest cannot write Assignments, so this goes
         * through the Assignment service's system entry, with only the Id this link's digest named
         * and its own Contact owns (checked in changeAssignment).
         */
        void cancelBooking() {
            if (bookingToCancel == null) {
                return;
            }
            PW_CancelRequestDto request = new PW_CancelRequestDto();
            request.assignmentIds = new List<Id>{ bookingToCancel };
            request.notify = 'Email';
            PW_AssignmentSystem.cancelAsSystem(request);
        }

        private SObject changeRegistration(PW_Registration__c registration) {
            String status = registration?.PW_Status__c;
            Boolean open = status == 'Registered' || status == 'Waitlisted';
            done = open;
            return open && action == 'Cancel'
                ? new PW_Registration__c(Id = registration.Id, PW_Status__c = 'Cancelled')
                : null;
        }
    }
}
