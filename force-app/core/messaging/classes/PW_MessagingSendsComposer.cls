/**
 * Builds the Queued Messages for `Messaging.sendTemplated`: checks each send's recipient and
 * template, fills the template's two custom labels (`PW_Shift_Confirmation` reads
 * `PW_Email_Shift_Confirmation_Subject` and `PW_Email_Shift_Confirmation_Body`) in the person's
 * language, and says whether the email may go out now or waits for quiet hours. A send whose
 * related record is a Bulk Send is tied to it and always waits for the Bulk Send's Send At.
 *
 * Rules, per template class (mirroring `optOut` in score/templates):
 * - every template: nobody with Email Opt Out checked gets email, except the sign-in link they
 *   asked for;
 * - news: only people with News Email Opt-In checked and Preferred Channel Email;
 * - operational (a coordinator's bulk message to a roster): everyone with Preferred Channel
 *   Email; the Broadcasts part checks News Email Opt-In itself for a bulk send that is news;
 * - reminder: only people with Shift Reminders on;
 * - quiet hours: email to a person (a Contact) waits while it is quiet hours for them (their own
 *   hours, else Portwood Settings, in the Default Time Zone), except urgent identity mail (the
 *   urgent class: the sign-in link and email address changes). Staff Users and plain addresses get email at once.
 *
 * Every email starts with a greeting (`PW_Email_Greeting` with the `firstName` merge value, or
 * `PW_Email_Greeting_No_Name`) and ends with the footer (`PW_Email_Footer`, naming the organization).
 * News, operational, and reminder email add `PW_Email_Footer_Unsubscribe` with the link to the
 * person's message choices in the portal. A label with no translation in the person's language is
 * read in English, and the Error Log names it once per transaction.
 *
 * Hidden merge values (sign-in links and codes, invite, approve, and verify links, one-click
 * keys; see `PW_MessagingHiddenLinks`) are rendered only into the email that goes out. The stored Message
 * body shows the label `PW_Email_Hidden_Value` instead, so nobody who can read Messages can reuse them. Because the
 * link is not stored, an email that carries one never waits: it goes out at once or fails.
 */
public inherited sharing class PW_MessagingSendsComposer {
    /** Label key for a person who cannot get this email (no address, opted out). */
    public static final String LABEL_NO_RECIPIENT = 'PW_Error_Msg_No_Recipients';

    // optOut urgent in score/templates: no opt-out, no Preferred Channel, no quiet hours.
    private static final Set<String> URGENT_TEMPLATES = new Set<String>{
        'PW_Login_Link',
        'PW_Address_Change_Approve',
        'PW_Address_Change_Verify',
        'PW_Address_Changed'
    };
    private static final String HIDDEN_VALUE_LABEL = 'PW_Email_Hidden_Value';
    // The greeting with the first name, or the one for when it is not known.
    private static final Set<String> NEWS_TEMPLATES = new Set<String>{
        'PW_Shift_Invite',
        'PW_We_Miss_You',
        'PW_New_Shifts_Nudge'
    };
    private static final Set<String> OPERATIONAL_TEMPLATES = new Set<String>{ 'PW_Bulk_Message' };
    private static final Set<String> REMINDER_TEMPLATES = new Set<String>{
        'PW_Survey_Invite',
        'PW_Shift_Reminder',
        'PW_Event_Reminder',
        'PW_Cover_Needed',
        'PW_Open_Shift_Offer'
    };
    // News, operational, and reminder email carry the unsubscribe line; transactional does not.
    private static final Set<String> UNSUBSCRIBE_TEMPLATES = new Set<String>();
    private static final String ENGLISH = 'en_US';
    private static final String SPANISH = 'es';
    // Languages a send to a plain address may name; blank is English.
    private static final Set<String> LANGUAGES = new Set<String>{ '', ENGLISH, SPANISH };
    private static final Integer DEFAULT_QUIET_START = 21;
    private static final Integer DEFAULT_QUIET_END = 8;
    private static final Integer KEY_MAX_LENGTH = 80;
    private static final Integer THREAD_REF_MAX_LENGTH = 80;
    private static final Integer ADDRESS_MAX_LENGTH = 80;
    private static final Integer SUBJECT_MAX_LENGTH = 255;
    private static final Integer BODY_MAX_LENGTH = 32768;
    private static final Pattern EMAIL_FORMAT = Pattern.compile('^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$');
    private static final Pattern LEFTOVER_PLACEHOLDER = Pattern.compile('\\{[A-Za-z0-9_]+\\}');

    private final Map<Id, Contact> contacts;
    private final Map<Id, User> users;
    private final QuietHours quiet;
    private final Words words;

    /** Labels read in English because the person's language has no translation; for tests. */
    @TestVisible
    private static Set<String> untranslated = new Set<String>();

    static {
        UNSUBSCRIBE_TEMPLATES.addAll(NEWS_TEMPLATES);
        UNSUBSCRIBE_TEMPLATES.addAll(OPERATIONAL_TEMPLATES);
        UNSUBSCRIBE_TEMPLATES.addAll(REMINDER_TEMPLATES);
    }

    /**
     * Reads every Contact and User the sends name, once.
     * @param sends the sends of one call
     * @param now the time the sends are made, for quiet hours
     */
    public PW_MessagingSendsComposer(List<PW_TemplatedSendDto> sends, Datetime now) {
        Set<Id> contactIds = new Set<Id>();
        Set<Id> userIds = new Set<Id>();
        for (PW_TemplatedSendDto send : sends) {
            addIfType(contactIds, send?.contactId, Contact.SObjectType);
            addIfType(userIds, send?.userId, User.SObjectType);
        }
        contacts = PW_MessagingSendsSystem.contactsForSend(contactIds);
        users = PW_MessagingSendsSystem.usersForSend(userIds);
        quiet = new QuietHours(now);
        words = new Words(untranslated, UNSUBSCRIBE_TEMPLATES);
    }

    /**
     * Checks one send and builds its Queued Message.
     * @param send the send
     * @return the Message and whether it may go out now
     * @throws PW_Exception PW_Error_Validation or PW_Error_Msg_No_Recipients when it cannot be sent
     */
    public Composed compose(PW_TemplatedSendDto send) {
        if (send == null || String.isBlank(send.templateKey) || send.templateKey.length() > KEY_MAX_LENGTH) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'A send has no template');
        }
        Recipient person = resolve(send);
        person.checkAllowed(send.templateKey);
        Composed item = new Composed();
        Map<String, String> stored = PW_MessagingHiddenLinks.storedValues(
            send.mergeValues,
            words.label(HIDDEN_VALUE_LABEL, person.language)
        );
        Boolean keptApart = PW_MessagingHiddenLinks.keepsApart(send.templateKey, stored);
        item.sendNow = keptApart || !quiet.holds(send.templateKey, person.toContact);
        item.message = new PW_Message__c(
            PW_Contact__c = person.toContact?.Id,
            PW_User__c = person.userId,
            PW_Direction__c = 'Outbound',
            PW_Channel__c = 'Email',
            PW_Status__c = PW_MessagingSendsSelector.STATUS_QUEUED,
            PW_Provider__c = 'Salesforce',
            PW_Email_Address__c = person.address,
            PW_Template_Name__c = send.templateKey,
            PW_Related_Record_Id__c = send.relatedRecordId,
            PW_Thread_Ref__c = send.threadRef?.left(THREAD_REF_MAX_LENGTH),
            PW_Sent_By__c = PW_MessagingHiddenLinks.sentBy(send.templateKey),
            PW_Subject__c = words.text(labelName(send, 'Subject'), person.language, stored ?? send.mergeValues)
                .replaceAll('[\\r\\n]+', ' ')
                .abbreviate(SUBJECT_MAX_LENGTH),
            // A conversation template stores only the words written; every other email stores its framed text.
            PW_Body__c = (PW_MessagingHiddenLinks.storedBody(send.templateKey, send.mergeValues) ??
                    words.framed(send, person.language, stored ?? send.mergeValues))
                .abbreviate(BODY_MAX_LENGTH)
        );
        if (keptApart) {
            item.hiddenBody = words.framed(send, person.language, send.mergeValues).abbreviate(BODY_MAX_LENGTH);
        }
        if (send.relatedRecordId?.getSObjectType() == PW_Broadcast__c.SObjectType) {
            // A Bulk Send's Messages wait for its Send At; releaseHeldSends sends them.
            item.message.PW_Broadcast__c = send.relatedRecordId;
            item.sendNow = false;
        }
        return item;
    }

    /**
     * Whether a template goes out at once, opt-out and quiet hours aside.
     * @param templateKey the template
     * @return true for the sign-in link and email address changes
     */
    public static Boolean isUrgent(String templateKey) {
        return URGENT_TEMPLATES.contains(templateKey);
    }

    private static String labelName(PW_TemplatedSendDto send, String part) {
        return 'PW_Email_' + send.templateKey.removeStart('PW_') + '_' + part;
    }

    private Recipient resolve(PW_TemplatedSendDto send) {
        Set<Object> given = new Set<Object>{ send.contactId, send.userId, send.emailAddress?.trim() };
        given.removeAll(new Set<Object>{ null, '' });
        Integer named = given.size();
        if (named != 1) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'A send names ' + named + ' recipients');
        }
        Recipient person = new Recipient();
        if (send.contactId != null) {
            person.useContact(send.contactId, contacts.get(send.contactId));
        } else if (send.userId != null) {
            person.useUser(send.userId, users.get(send.userId));
        } else {
            person.useAddress(send.emailAddress.trim(), send.language);
        }
        return person;
    }

    private void addIfType(Set<Id> ids, Id candidate, Schema.SObjectType expected) {
        if (candidate?.getSObjectType() == expected) {
            ids.add(candidate);
        }
    }

    /**
     * Fills each {name} with its merge value and removes any left unfilled.
     * @param text the label text
     * @param mergeValues the values by name
     * @return the filled text
     */
    public static String render(String text, Map<String, String> mergeValues) {
        String filled = text;
        for (String key : mergeValues == null ? new Set<String>() : mergeValues.keySet()) {
            filled = filled.replace('{' + key + '}', String.valueOf(mergeValues.get(key) ?? ''));
        }
        return LEFTOVER_PLACEHOLDER.matcher(filled).replaceAll('');
    }

    /**
     * Whether an hour falls in quiet hours that may wrap past midnight. Equal start and end means
     * none.
     * @param hour the hour, 0 to 23
     * @param startHour when quiet hours start
     * @param endHour when they end
     * @return true when the hour is quiet
     */
    public static Boolean isQuietHour(Integer hour, Integer startHour, Integer endHour) {
        if (startHour == endHour) {
            return false;
        }
        return startHour < endHour ? hour >= startHour && hour < endHour : hour >= startHour || hour < endHour;
    }

    /**
     * One built email: its Queued Message, and whether it may go out now.
     */
    public inherited sharing class Composed {
        /** The Queued Message, not saved yet. */
        public PW_Message__c message;
        /** False while the email waits for quiet hours. */
        public Boolean sendNow;
        /** The body with its hidden links, for the outgoing email only; null when it has none. */
        public String hiddenBody;
    }

    /**
     * Whether email to a person waits for the end of their quiet hours at one moment.
     */
    public inherited sharing class QuietHours {
        private final Integer hour;
        private final Decimal orgStart;
        private final Decimal orgEnd;

        /**
         * Reads the org's quiet hours and the hour at a moment.
         * @param at the moment
         */
        public QuietHours(Datetime at) {
            PW_Settings__mdt config = PW_Settings__mdt.getInstance('Default');
            orgStart = config?.PW_Quiet_Hours_Start__c;
            orgEnd = config?.PW_Quiet_Hours_End__c;
            String zone = String.isBlank(config?.PW_Default_Time_Zone__c)
                ? UserInfo.getTimeZone().getID()
                : config.PW_Default_Time_Zone__c;
            hour = Integer.valueOf(at.format('H', zone));
        }

        /**
         * Whether email of a template to a person waits.
         * @param templateKey the template
         * @param person the Contact with its quiet hours, or null for staff and plain addresses
         * @return true while it is quiet hours for them
         */
        public Boolean holds(String templateKey, Contact person) {
            if (person == null || isUrgent(templateKey)) {
                return false;
            }
            return isQuietHour(
                hour,
                hourOf(person.PW_Quiet_Start_Hour__c ?? orgStart, DEFAULT_QUIET_START),
                hourOf(person.PW_Quiet_End_Hour__c ?? orgEnd, DEFAULT_QUIET_END)
            );
        }

        /**
         * The held Messages that may go out now: those whose person is past their quiet hours
         * (Bulk Send Messages included).
         * @param held the held Messages
         * @param people the quiet hours of their Contacts, by Id
         * @return the Messages to send
         */
        public List<PW_Message__c> readyToSend(List<PW_Message__c> held, Map<Id, Contact> people) {
            List<PW_Message__c> ready = new List<PW_Message__c>();
            for (PW_Message__c message : held) {
                if (!holds(message.PW_Template_Name__c, people.get(message.PW_Contact__c))) {
                    ready.add(message);
                }
            }
            return ready;
        }

        private Integer hourOf(Decimal chosen, Integer fallback) {
            return chosen == null ? fallback : Math.mod(chosen.intValue(), 24);
        }
    }

    /**
     * The words of an email: labels in the person's language, read once per call, and the
     * greeting and footer around a template's body.
     */
    private inherited sharing class Words {
        // Words keeps its own constants: an inner class built while the outer one is being made
        // can read the outer constants as null.
        private final String english = 'en_US';
        private final Map<Boolean, String> greetingByNamed = new Map<Boolean, String>{
            true => 'PW_Email_Greeting',
            false => 'PW_Email_Greeting_No_Name'
        };
        private final String footerLabel = 'PW_Email_Footer';
        private final String unsubscribeLabel = 'PW_Email_Footer_Unsubscribe';
        private final String preferencesPath = '/#/messages';
        private final Map<String, String> labelCache = new Map<String, String>();
        private final String orgName = PW_Settings__mdt.getInstance('Default')?.PW_Org_Display_Name__c ??
            UserInfo.getOrganizationName();
        private final Set<String> untranslated;
        private final Set<String> unsubscribeTemplates;
        private String preferencesLink;

        /**
         * Starts the words of one call.
         * @param untranslated labels to treat as having no translation, for tests
         * @param unsubscribeTemplates templates whose footer offers a way to get fewer emails
         */
        Words(Set<String> untranslated, Set<String> unsubscribeTemplates) {
            this.untranslated = untranslated;
            this.unsubscribeTemplates = unsubscribeTemplates;
        }

        String text(String name, String language, Map<String, String> mergeValues) {
            return render(label(name, language), mergeValues);
        }

        /**
         * The template's body between the greeting and the footer, in the person's language.
         * @param send the send, whose firstName merge value names the person
         * @param language en_US or es
         * @param mergeValues the values to fill the body with (hidden values replaced when logging)
         * @return the framed body
         */
        String framed(PW_TemplatedSendDto send, String language, Map<String, String> mergeValues) {
            String firstName = send.mergeValues?.get('firstName');
            String greeting = render(
                label(greetingByNamed.get(String.isNotBlank(firstName)), language),
                new Map<String, String>{ 'firstName' => firstName }
            );
            String footer = render(label(footerLabel, language), new Map<String, String>{ 'orgName' => orgName });
            if (unsubscribeTemplates.contains(send.templateKey)) {
                String link = preferencesLink();
                footer += ' ' + render(label(unsubscribeLabel, language), new Map<String, String>{ 'link' => link });
            }
            return greeting + '\n\n' + text(labelName(send, 'Body'), language, mergeValues) + '\n\n' + footer;
        }

        // The portal address costs queries, so it is read once a call, not once an email.
        private String preferencesLink() {
            preferencesLink = preferencesLink ?? (PW_PortalAddress.baseUrl() ?? '') + preferencesPath;
            return preferencesLink;
        }

        String label(String name, String language) {
            String cacheKey = name + '|' + language;
            if (!labelCache.containsKey(cacheKey)) {
                labelCache.put(cacheKey, labelOrNull(name, language));
            }
            String template = labelCache.get(cacheKey);
            if (template == null) {
                throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'No label ' + name);
            }
            return template;
        }

        private String labelOrNull(String name, String language) {
            String english;
            try {
                english = System.Label.get('', name, this.english);
            } catch (System.InvalidParameterValueException missing) {
                return null;
            }
            if (language == this.english) {
                return english;
            }
            if (untranslated.contains(name) || !System.Label.translationExists('', name, language)) {
                PW_ErrorLog.log(
                    'PW_MessagingSendsComposer',
                    'Label ' + name + ' has no ' + language + ' text, so it was sent in English',
                    PW_ErrorLog.SEVERITY_WARNING
                );
                return english;
            }
            return System.Label.get('', name, language);
        }
    }

    /**
     * Who one email goes to, at which address, and in which language.
     */
    private inherited sharing class Recipient {
        Contact toContact;
        Id userId;
        String address;
        String language = ENGLISH;

        void useContact(Id contactId, Contact person) {
            requireType(contactId, Contact.SObjectType);
            if (person == null) {
                throw PW_Exception.validation(LABEL_NO_RECIPIENT, 'The Contact was not found');
            }
            toContact = person;
            address = person.Email;
            language = person.PW_Preferred_Language__c == SPANISH ? SPANISH : ENGLISH;
        }

        void useUser(Id id, User person) {
            requireType(id, User.SObjectType);
            if (person == null) {
                throw PW_Exception.validation(LABEL_NO_RECIPIENT, 'The User was not found or is inactive');
            }
            userId = id;
            address = person.Email;
            language = (person.LanguageLocaleKey ?? '').startsWith(SPANISH) ? SPANISH : ENGLISH;
        }

        void useAddress(String emailAddress, String chosenLanguage) {
            if (emailAddress.length() > ADDRESS_MAX_LENGTH || !EMAIL_FORMAT.matcher(emailAddress).matches()) {
                throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'emailAddress is not an email address');
            }
            if (!LANGUAGES.contains(chosenLanguage ?? '')) {
                throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'language is en_US or es');
            }
            address = emailAddress;
            language = chosenLanguage == SPANISH ? SPANISH : ENGLISH;
        }

        void checkAllowed(String templateKey) {
            if (String.isBlank(address)) {
                throw PW_Exception.validation(LABEL_NO_RECIPIENT, 'The recipient has no email address');
            }
            if (
                toContact != null &&
                !isUrgent(templateKey) &&
                !PW_MessagingHiddenLinks.isConversation(templateKey) &&
                !takes(templateKey)
            ) {
                throw PW_Exception.validation(LABEL_NO_RECIPIENT, 'The recipient does not take this kind of email');
            }
        }

        private Boolean takes(String templateKey) {
            if (toContact.HasOptedOutOfEmail) {
                return false;
            }
            Boolean byEmail = toContact.PW_Preferred_Channel__c != 'Portal Only';
            if (NEWS_TEMPLATES.contains(templateKey)) {
                return toContact.PW_Email_Opt_In__c && byEmail;
            }
            if (OPERATIONAL_TEMPLATES.contains(templateKey)) {
                return byEmail;
            }
            return !REMINDER_TEMPLATES.contains(templateKey) || toContact.PW_Reminders_Enabled__c;
        }

        private void requireType(Id candidate, Schema.SObjectType expected) {
            if (candidate.getSObjectType() != expected) {
                throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'The recipient Id has the wrong type');
            }
        }
    }
}
