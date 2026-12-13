/**
 * The Profile part of the PortalIdentity service (score/contracts/portal-identity.yaml): the
 * signed-in volunteer's contact details, friend referrals, and portal users for large org mode.
 *
 * Portal operations act only on the Contact of the identity `PW_IdentityResolver` resolved; they
 * take no record Id, and their reads and saves go through `PW_PortalIdentityProfileSystem`, filtered
 * to that Contact. The staff operation reads Contacts in user mode through
 * `PW_PortalIdentityProfileSelector` before it makes any User.
 */
public with sharing class PW_PortalIdentityProfileService implements PW_IPortalIdentityProfileService {
    /** The most people one createPortalUsers call takes. */
    public static final Integer MAX_ITEMS = 200;
    /** Friend invites per person per day when Portwood Settings has none. */
    public static final Integer DEFAULT_REFERRALS_PER_DAY = 10;
    /** The template a referral sends. */
    public static final String FRIEND_INVITE_TEMPLATE = 'PW_Friend_Invite';
    /** The message the portal shows after a referral, the same for every friend. */
    public static final String REFERRAL_SENT_KEY = 'myProfile.refer.sent';
    /** The portal page a friend lands on. */
    public static final String JOIN_PATH = '/#/apply';

    @TestVisible
    private static final String LABEL_EMAIL_TAKEN = 'PW_Error_Idn_Email_Taken';
    @TestVisible
    private static final String LABEL_TOO_MANY = 'PW_Error_Too_Many';
    @TestVisible
    private static final String LABEL_FEATURE_OFF = 'PW_Error_Feature_Off';
    @TestVisible
    private static final String LABEL_NOT_FOUND = 'PW_Error_Not_Found';
    @TestVisible
    private static final String RATE_KEY_PREFIX = 'referral:contact:';

    private static final Integer DAY_SECONDS = 86400;
    private static final String SETTINGS_RECORD = 'Default';
    private static final Set<String> LARGE_MODES = new Set<String>{ 'Large', 'Both' };
    private static final String LOG_SOURCE = 'PW_PortalIdentityProfileService';
    private static final String DEFAULT_LANGUAGE = 'en_US';

    // Portwood Settings; tests set their own.
    @TestVisible
    private static PW_Settings__mdt settingsOverride = PW_Settings__mdt.getInstance(SETTINGS_RECORD);
    private static final ProfileRules RULES = new ProfileRules();

    private final PW_PortalIdentityProfileSelector selector;

    /**
     * Builds the service. Touches no data.
     */
    public PW_PortalIdentityProfileService() {
        this.selector = new PW_PortalIdentityProfileSelector();
    }

    /**
     * The signed-in volunteer's contact details.
     * @param identity the resolved portal identity
     * @return contact details the volunteer may see and change; never the date of birth
     */
    public PW_MyProfileDto getMyProfile(PW_Identity identity) {
        return toProfile(requireContact(PW_PortalIdentityProfileSystem.profileOf(requireSelf(identity))));
    }

    /**
     * Saves the signed-in volunteer's contact details, but never the email (A13). A new email
     * starts an email change instead (`PW_PortalIdentityEmailChangeService`): the current address
     * must approve it, then the new one verify it, so a stolen session alone cannot move the
     * account. Email change requests are limited per person per day, and a new email that belongs
     * to someone else is refused within that limit, so the profile cannot be used to find out who
     * volunteers.
     * @param identity the resolved portal identity
     * @param profile the details to save; optional fields left blank are cleared
     * @return the saved details, with the email as it still is; when a change started, also
     *   messageKey myProfile.email.checkCurrent and the pendingEmail it moves to
     */
    public PW_MyProfileDto saveMyProfile(PW_Identity identity, PW_MyProfileDto profile) {
        Id contactId = requireSelf(identity);
        PW_MyProfileDto clean = RULES.cleanProfileOf(profile);
        String newEmail = clean.email;
        String currentEmail = currentEmailIfFree(contactId, PW_Digest.normalizeEmail(newEmail));
        Boolean changing = !PW_Digest.normalizeEmail(currentEmail).equals(PW_Digest.normalizeEmail(newEmail));
        try {
            PW_PortalIdentityProfileSystem.saveProfile(toContact(contactId, clean));
        } catch (DmlException error) {
            PW_ErrorLog.log(LOG_SOURCE, error, contactId);
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'The profile could not be saved');
        }
        clean.email = currentEmail;
        if (changing) {
            new PW_PortalIdentityEmailChangeService()
                .start(
                    new Contact(
                        Id = contactId,
                        Email = currentEmail,
                        PW_Preferred_Language__c = clean.preferredLanguage
                    ),
                    newEmail
                );
            clean.messageKey = PW_PortalIdentityEmailChangeService.MESSAGE_CHECK_CURRENT;
            clean.pendingEmail = newEmail;
        }
        return clean;
    }

    /**
     * Sends a friend an invitation to volunteer. The friend is never looked up, so the answer and
     * the work are the same whether or not the friend already volunteers.
     * @param identity the resolved portal identity
     * @param referral the friend's name and email, and an optional note
     * @return the same answer for every friend
     */
    public PW_SubmitResultDto referFriend(PW_Identity identity, PW_ReferralInputDto referral) {
        Id contactId = requireSelf(identity);
        PW_ReferralInputDto clean = RULES.cleanReferralOf(referral);
        PW_RateLimiter.check(RATE_KEY_PREFIX + contactId, referralsPerDay(), DAY_SECONDS);
        Contact sender = requireContact(PW_PortalIdentityProfileSystem.profileOf(contactId));
        PW_TemplatedSendDto send = new PW_TemplatedSendDto();
        send.emailAddress = clean.friendEmail;
        send.templateKey = FRIEND_INVITE_TEMPLATE;
        send.relatedRecordId = contactId;
        send.mergeValues = new Map<String, String>{
            'friendName' => clean.friendName,
            'senderName' => sender.Name,
            'note' => String.isBlank(clean.note) ? '' : clean.note,
            'joinLink' => joinLink()
        };
        // Messaging logs each send as a Message, sent or not; the answer is the same either way.
        PW_MessagingServices.sends().sendTemplated(new List<PW_TemplatedSendDto>{ send });
        PW_SubmitResultDto result = new PW_SubmitResultDto();
        result.accepted = true;
        result.messageKey = REFERRAL_SENT_KEY;
        return result;
    }

    /**
     * Makes Experience Cloud users for Active volunteers the running user can see, with the profile
     * named in Portal User Profile (blank means the portal site's default). People who already have
     * a user count as done. Sign-In Mode Small answers Feature Off.
     * @param contactIds the Contacts, at most 200
     * @return one result per item, in order
     */
    public List<PW_RecordResultDto> createPortalUsers(List<Id> contactIds) {
        if (contactIds == null || contactIds.isEmpty()) {
            return new List<PW_RecordResultDto>();
        }
        if (contactIds.size() > MAX_ITEMS) {
            throw new PW_Exception('More than 200 people').withLabelKey(LABEL_TOO_MANY);
        }
        if (!LARGE_MODES.contains(settingsOverride?.PW_Identity_Mode__c)) {
            throw new PW_Exception('Portal users need large org mode').withLabelKey(LABEL_FEATURE_OFF);
        }
        Set<Id> unique = new Set<Id>(contactIds);
        unique.remove(null);
        PortalUsers batch = new PortalUsers(selector.selectForPortalUsers(unique));
        batch.profileId = PW_PortalIdentityProfileSystem.portalProfileId(
            settingsOverride?.PW_Portal_Profile__c,
            PW_PortalAddress.SITE_LABEL
        );
        if (batch.profileId == null) {
            throw new PW_Exception('No portal profile with an Experience Cloud license')
                .withLabelKey(LABEL_FEATURE_OFF);
        }
        return batch.make(contactIds);
    }

    private static Id requireSelf(PW_Identity identity) {
        if (identity == null || !identity.hasScope(PW_Identity.SCOPE_SELF)) {
            throw PW_Exception.notAuthorized('The profile needs a signed-in volunteer');
        }
        return identity.contactId;
    }

    private static Contact requireContact(Contact person) {
        if (person == null) {
            throw PW_Exception.notAuthorized('The session Contact no longer exists');
        }
        return person;
    }

    // One query finds the volunteer and anyone else on the asked-for address. Keeping the address
    // the volunteer has is always fine, even one shared with someone. Asking for another one counts
    // first, so past the day's limit every change gets the same refusal, taken or not; within it,
    // an address someone else uses is refused. Returns the volunteer's address now.
    private static String currentEmailIfFree(Id contactId, String normalized) {
        Contact self;
        Boolean usedByOther = false;
        for (Contact found : PW_PortalIdentityProfileSystem.selfAndEmailOwners(contactId, normalized)) {
            if (found.Id == contactId) {
                self = found;
            } else {
                usedByOther = true;
            }
        }
        requireContact(self);
        if (!PW_Digest.normalizeEmail(self.Email).equals(normalized)) {
            PW_PortalIdentityEmailChangeService.countRequest(contactId);
            if (usedByOther) {
                throw PW_Exception.validation(LABEL_EMAIL_TAKEN, 'The new email belongs to another Contact');
            }
        }
        return self.Email;
    }

    private static PW_MyProfileDto toProfile(Contact person) {
        PW_MyProfileDto dto = new PW_MyProfileDto();
        dto.firstName = person.FirstName;
        dto.lastName = person.LastName;
        dto.email = person.Email;
        dto.phone = person.Phone;
        dto.mailingCity = person.MailingCity;
        dto.mailingPostalCode = person.MailingPostalCode;
        dto.emergencyContactName = person.PW_Emergency_Contact_Name__c;
        dto.emergencyContactPhone = person.PW_Emergency_Contact_Phone__c;
        dto.preferredLanguage = String.isBlank(person.PW_Preferred_Language__c)
            ? DEFAULT_LANGUAGE
            : person.PW_Preferred_Language__c;
        return dto;
    }

    // Only the fields a volunteer may change; nothing else on the Contact is touched. Email changes
    // only through a confirmed email change.
    private static Contact toContact(Id contactId, PW_MyProfileDto clean) {
        return new Contact(
            Id = contactId,
            FirstName = clean.firstName,
            LastName = clean.lastName,
            Phone = clean.phone,
            MailingCity = clean.mailingCity,
            MailingPostalCode = clean.mailingPostalCode,
            PW_Emergency_Contact_Name__c = clean.emergencyContactName,
            PW_Emergency_Contact_Phone__c = clean.emergencyContactPhone,
            PW_Preferred_Language__c = clean.preferredLanguage
        );
    }

    private static Integer referralsPerDay() {
        Decimal configured = settingsOverride?.PW_Referrals_Per_Day__c;
        return configured != null && configured >= 1 ? configured.intValue() : DEFAULT_REFERRALS_PER_DAY;
    }

    private static String joinLink() {
        String base = PW_PortalAddress.baseUrl();
        return String.isBlank(base) ? '' : base.removeEnd('/') + JOIN_PATH;
    }

    private static PW_RecordResultDto recordResult(Id recordId, Boolean success, String errorKey) {
        PW_RecordResultDto result = new PW_RecordResultDto();
        result.recordId = recordId;
        result.success = success;
        result.errorKey = errorKey;
        return result;
    }

    /**
     * The checks every answer from the portal passes before anything is read or saved: required
     * answers, lengths, formats, no control characters, and no links in what goes into an email.
     */
    @TestVisible
    private class ProfileRules {
        // Every format refuses control characters. Text that goes into an email from the
        // organization may hold no links.
        private final String plain = '[^\\p{Cntrl}]*';
        private final String noLinks = '(?!.*(://|www\\.))[^\\p{Cntrl}]*';
        private final String email = '[^@\\s\\p{Cntrl}]+@[^@\\s\\p{Cntrl}]+\\.[^@\\s\\p{Cntrl}]+';
        private final String phone = '\\+?[0-9 ().\\-/]{3,30}( ?(x|ext\\.?) ?[0-9]{1,6})?';
        private final String postal = '[a-z0-9 \\-]{2,20}';

        /**
         * Checks and trims a profile.
         * @param profile the profile from the portal
         * @return a clean copy
         */
        @TestVisible
        PW_MyProfileDto cleanProfileOf(PW_MyProfileDto profile) {
            check(profile != null, 'A profile is required');
            PW_MyProfileDto clean = new PW_MyProfileDto();
            clean.firstName = need(profile.firstName, 40, plain);
            clean.lastName = need(profile.lastName, 80, plain);
            clean.email = need(profile.email, 80, email);
            clean.phone = may(profile.phone, 40, phone);
            clean.mailingCity = may(profile.mailingCity, 40, plain);
            clean.mailingPostalCode = may(profile.mailingPostalCode, 20, postal);
            clean.emergencyContactName = may(profile.emergencyContactName, 120, plain);
            clean.emergencyContactPhone = may(profile.emergencyContactPhone, 40, phone);
            clean.preferredLanguage = need(profile.preferredLanguage, 10, plain);
            check(languages().contains(clean.preferredLanguage), 'Unknown language');
            return clean;
        }

        /**
         * Checks and trims a referral. The note becomes one line.
         * @param referral the referral from the portal
         * @return a clean copy
         */
        PW_ReferralInputDto cleanReferralOf(PW_ReferralInputDto referral) {
            check(referral != null, 'A referral is required');
            PW_ReferralInputDto clean = new PW_ReferralInputDto();
            clean.friendName = need(referral.friendName, 120, noLinks);
            clean.friendEmail = need(referral.friendEmail, 80, email);
            clean.note = may(referral.note == null ? null : referral.note.normalizeSpace(), 500, noLinks);
            return clean;
        }

        // A trimmed answer that may not be blank.
        private String need(String value, Integer maxLength, String format) {
            String clean = may(value, maxLength, format);
            check(clean != null, 'A required answer is blank');
            return clean;
        }

        // A trimmed answer, or null when blank. Formats are matched in lowercase.
        private String may(String value, Integer maxLength, String format) {
            String clean = String.isBlank(value) ? null : value.trim();
            check(
                clean == null || (clean.length() <= maxLength && Pattern.matches(format, clean.toLowerCase())),
                'An answer is too long or badly formed'
            );
            return clean;
        }

        private void check(Boolean valid, String detail) {
            if (!valid) {
                throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, detail);
            }
        }

        private Set<String> languages() {
            Set<String> values = new Set<String>();
            for (Schema.PicklistEntry entry : Contact.PW_Preferred_Language__c.getDescribe().getPicklistValues()) {
                if (entry.isActive()) {
                    values.add(entry.getValue());
                }
            }
            return values;
        }
    }
    /**
     * One createPortalUsers call: the Contacts the running user can see, who already has a user,
     * and the profile new users get.
     */
    private class PortalUsers {
        private final Map<Id, Contact> visible;
        private final Set<Id> withUsers;
        private final Map<Id, PW_RecordResultDto> resultById = new Map<Id, PW_RecordResultDto>();
        Id profileId;

        PortalUsers(List<Contact> people) {
            this.visible = new Map<Id, Contact>(people);
            this.withUsers = PW_PortalIdentityProfileSystem.contactsWithUsers(visible.keySet());
        }

        // One result per item asked for, in order; a person asked for twice gets the same result.
        List<PW_RecordResultDto> make(List<Id> contactIds) {
            List<User> newUsers = new List<User>();
            for (Id contactId : visible.keySet()) {
                String refusal = refusalFor(visible.get(contactId));
                if (refusal != null || withUsers.contains(contactId)) {
                    resultById.put(contactId, recordResult(contactId, refusal == null, refusal));
                } else {
                    newUsers.add(PW_PortalIdentityProfileSystem.newPortalUser(visible.get(contactId), profileId));
                }
            }
            save(newUsers);
            List<PW_RecordResultDto> results = new List<PW_RecordResultDto>();
            for (Id contactId : contactIds) {
                PW_RecordResultDto result = resultById.get(contactId);
                results.add(result != null ? result : recordResult(contactId, false, LABEL_NOT_FOUND));
            }
            return results;
        }

        private String refusalFor(Contact person) {
            if (withUsers.contains(person.Id)) {
                return null;
            }
            Boolean ready =
                person.PW_Volunteer_Status__c == 'Active' &&
                person.AccountId != null &&
                String.isNotBlank(person.Email) &&
                PW_PortalIdentityProfileSystem.usernameFor(person).length() <= 80;
            return ready ? null : PW_Exception.LABEL_VALIDATION;
        }

        private void save(List<User> newUsers) {
            Map<Id, String> errorKeyByContact = PW_PortalIdentityProfileSystem.insertUsers(newUsers);
            for (Id contactId : errorKeyByContact.keySet()) {
                String errorKey = errorKeyByContact.get(contactId);
                resultById.put(contactId, recordResult(contactId, errorKey == null, errorKey));
            }
        }
    }
}
