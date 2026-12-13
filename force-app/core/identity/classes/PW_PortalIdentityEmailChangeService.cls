/**
 * The EmailChange part of the PortalIdentity service (score/contracts/portal-identity.yaml, A13): a
 * portal email change that the current address approves first and the new address then verifies,
 * so a stolen portal session alone can never move an account, or its sign-in emails, to another
 * address.
 *
 * 1. `start`, from saveMyProfile: cancels the Contact's earlier changes, saves one Login Challenge
 *    (Purpose Email Change, Stage Awaiting Current, New Email) that holds only the SHA-256 digest
 *    of a new random key, and emails PW_Address_Change_Approve, with the key after "#link=", to the
 *    current address. The Contact's Email is not touched.
 * 2. `confirmEmailChange(key)`, public, with no session: a key at Awaiting Current approves (a new
 *    key replaces it, the Stage moves to Awaiting New, and PW_Address_Change_Verify goes to the new
 *    address); a key at Awaiting New verifies (the new address is checked again, the Contact's
 *    Email changes and the Contact trigger ends every session and open challenge (red team RT-02),
 *    the Stage is Done, New Email is cleared, and PW_Address_Changed goes to the old address).
 *
 * Keys are made like `PW_MagicLinkService`'s: 32 random bytes, stored only as a SHA-256 digest,
 * matched in constant time, working once (each step replaces or closes the digest) for 30 minutes,
 * and cancelled by a newer change. A raw key is held only in memory and in the email job until
 * Messaging has the email; it never goes into a challenge, a rate-limit row, a log, or an answer.
 * Every failed confirm answers the same PW_Error_Idn_Link_Expired.
 *
 * Limits through `PW_RateLimiter`: confirm attempts per network, as exchangeLink counts link
 * trades; and email change requests per Contact, 5 a day. Every request counts, so the Email
 * Taken answers are within that 5, and once it is used up every change is refused the same way,
 * whether or not the address is taken, and no more approve emails go out that day.
 */
public with sharing class PW_PortalIdentityEmailChangeService implements PW_IPortalIdentityEmailChangeService {
    /** Minutes an email change key works. */
    public static final Integer CHANGE_MINUTES = 30;
    /** Email change requests a Contact may make in a day, Email Taken answers included. */
    public static final Integer CHANGES_PER_DAY = 5;
    /** Confirm attempts allowed per network per window, as for sign-in link trades. */
    public static final Integer CONFIRMS_PER_WINDOW = PW_MagicLinkService.IP_REQUESTS_PER_WINDOW;
    /** Portal path of the page that reads the key from "#link=" and posts it to confirmEmailChange. */
    public static final String CONFIRM_PATH = '/confirm-email';
    /** Stage of a change waiting for the current address. */
    public static final String STAGE_AWAITING_CURRENT = 'Awaiting Current';
    /** Stage of a change waiting for the new address. */
    public static final String STAGE_AWAITING_NEW = 'Awaiting New';
    /** Stage of a finished change. */
    public static final String STAGE_DONE = 'Done';
    /** Message key in saveMyProfile's answer when the save started a change. */
    public static final String MESSAGE_CHECK_CURRENT = 'myProfile.email.checkCurrent';
    /** Message key after the current address approved. */
    public static final String MESSAGE_CHECK_NEW = 'myProfile.email.checkNew';
    /** Message key once the new address is verified. */
    public static final String MESSAGE_CHANGED = 'myProfile.email.changed';
    /** The email to the current address that approves a change. */
    public static final String APPROVE_TEMPLATE = 'PW_Address_Change_Approve';
    /** The email to the new address that verifies a change. */
    public static final String VERIFY_TEMPLATE = 'PW_Address_Change_Verify';
    /** The notice to the old address once a change is done. */
    public static final String CHANGED_TEMPLATE = 'PW_Address_Changed';
    /** Label key of every failed confirm. */
    public static final String LABEL_LINK_EXPIRED = 'PW_Error_Idn_Link_Expired';

    @TestVisible
    private static final String CHANGE_KEY_PREFIX = 'email-change:contact:';
    @TestVisible
    private static final String CONFIRM_KEY_PREFIX = 'email-change:ip:';
    private static final Integer DAY_SECONDS = 86400;
    private static final String LOG_SOURCE = 'PW_PortalIdentityEmailChangeService';
    // The languages TemplatedSend.language takes; any other is sent in English.
    private static final Set<String> SEND_LANGUAGES = new Set<String>{ 'en_US', 'es' };

    // The clock; tests move it to try expired keys.
    @TestVisible
    private static Datetime nowOverride;

    /**
     * Counts one email change request for a Contact, Email Taken answers included, before the new
     * address is looked at.
     * @param contactId the resolved identity's Contact
     * @throws PW_Exception.RateLimitedException past 5 requests in a day
     */
    public static void countRequest(Id contactId) {
        PW_RateLimiter.check(changeLimitKey(contactId), CHANGES_PER_DAY, DAY_SECONDS);
    }

    /**
     * Starts an email change: cancels the Contact's earlier ones, saves the new one at Awaiting
     * Current, and emails the approve link to the current address. Never writes the Contact.
     * @param person the resolved identity's Contact as saved: Id, Email (the address now, which
     *   must approve), and PW_Preferred_Language__c (the email's language)
     * @param newEmail the checked new address
     */
    public void start(Contact person, String newEmail) {
        Id contactId = person.Id;
        List<PW_Login_Challenge__c> changes = new List<PW_Login_Challenge__c>();
        for (PW_Login_Challenge__c earlier : PW_PortalIdentityEmailChangeSystem.openChangesFor(contactId)) {
            changes.add(closed(earlier));
        }
        String key = PW_Digest.randomUrlValue();
        changes.add(
            new PW_Login_Challenge__c(
                PW_Contact__c = contactId,
                PW_Purpose__c = PW_PortalIdentityEmailChangeSystem.PURPOSE_EMAIL_CHANGE,
                PW_Stage__c = STAGE_AWAITING_CURRENT,
                PW_New_Email__c = newEmail,
                PW_Link_Digest__c = PW_Digest.sha256Hex(key),
                PW_Expires_At__c = now().addMinutes(CHANGE_MINUTES),
                PW_Attempts__c = 0,
                PW_Consumed__c = false
            )
        );
        PW_PortalIdentityEmailChangeSystem.saveChanges(changes);
        mail(
            new Letter(APPROVE_TEMPLATE, person.Email, contactId)
                .writtenIn(person.PW_Preferred_Language__c)
                .put('newEmail', newEmail)
                .link('approveLink', key)
        );
    }

    /**
     * Uses a key from an email change link: approves at the current address, or verifies the new
     * one. Every failure gets the same answer.
     * @param linkKey the key from the link's "#link=" part, sent in the POST body
     * @return where the change stands
     * @throws PW_Exception.ValidationException PW_Error_Idn_Link_Expired for any key that does not work
     * @throws PW_Exception.RateLimitedException when this network tried too often
     */
    public PW_EmailChangeAckDto confirmEmailChange(String linkKey) {
        PW_RateLimiter.check(
            CONFIRM_KEY_PREFIX + PW_SourceNetwork.subject(null),
            CONFIRMS_PER_WINDOW,
            PW_MagicLinkService.WINDOW_SECONDS
        );
        PW_Login_Challenge__c change = PW_Digest.isUrlValue(linkKey) ? openChange(PW_Digest.sha256Hex(linkKey)) : null;
        if (change?.PW_Stage__c == STAGE_AWAITING_CURRENT) {
            return approve(change);
        }
        if (change?.PW_Stage__c == STAGE_AWAITING_NEW) {
            return verify(change);
        }
        throw refused();
    }

    /**
     * The rate-limit subject for a Contact's email change requests. `PW_RateLimiter` stores only
     * its SHA-256 digest, so the row holds a digest of the Contact Id and never an address.
     * @param contactId the Contact
     * @return the subject
     */
    @TestVisible
    private static String changeLimitKey(Id contactId) {
        return CHANGE_KEY_PREFIX + contactId;
    }

    // The one open change whose digest matches, compared in constant time; null when none.
    private static PW_Login_Challenge__c openChange(String digest) {
        PW_Login_Challenge__c match;
        for (PW_Login_Challenge__c candidate : PW_PortalIdentityEmailChangeSystem.openChangesByDigest(digest, now())) {
            if (
                PW_Digest.constantTimeEquals(candidate.PW_Link_Digest__c, digest) &&
                String.isNotBlank(candidate.PW_New_Email__c)
            ) {
                match = candidate;
            }
        }
        return match;
    }

    // The current address approved: a new key, for the new address, replaces the first one.
    private PW_EmailChangeAckDto approve(PW_Login_Challenge__c change) {
        String key = PW_Digest.randomUrlValue();
        change.PW_Link_Digest__c = PW_Digest.sha256Hex(key);
        change.PW_Stage__c = STAGE_AWAITING_NEW;
        change.PW_Expires_At__c = now().addMinutes(CHANGE_MINUTES);
        PW_PortalIdentityEmailChangeSystem.saveChanges(new List<PW_Login_Challenge__c>{ change });
        mail(
            new Letter(VERIFY_TEMPLATE, change.PW_New_Email__c, change.PW_Contact__c)
                .writtenIn(languageOf(change))
                .link('verifyLink', key)
        );
        return ack(MESSAGE_CHECK_NEW);
    }

    // The new address answered: check it again, then move the Contact to it. A change that cannot
    // finish is closed, so its key never works again, and answers like any failed link.
    private PW_EmailChangeAckDto verify(PW_Login_Challenge__c change) {
        Id contactId = change.PW_Contact__c;
        String oldEmail = change.PW_Contact__r?.Email;
        String newEmail = change.PW_New_Email__c;
        closed(change);
        if (PW_PortalIdentityEmailChangeSystem.usedByAnother(contactId, PW_Digest.normalizeEmail(newEmail))) {
            PW_PortalIdentityEmailChangeSystem.saveChanges(new List<PW_Login_Challenge__c>{ change });
            throw refused();
        }
        try {
            PW_PortalIdentityEmailChangeSystem.changeEmail(contactId, newEmail);
        } catch (DmlException error) {
            // Only the kind of failure: a save error can quote the addresses.
            PW_ErrorLog.log(
                LOG_SOURCE,
                'A verified email change could not be saved: ' + error.getDmlType(0),
                PW_ErrorLog.SEVERITY_WARNING
            );
            PW_PortalIdentityEmailChangeSystem.saveChanges(new List<PW_Login_Challenge__c>{ change });
            throw refused();
        }
        change.PW_Stage__c = STAGE_DONE;
        PW_PortalIdentityEmailChangeSystem.saveChanges(new List<PW_Login_Challenge__c>{ change });
        mail(new Letter(CHANGED_TEMPLATE, oldEmail, contactId).writtenIn(languageOf(change)).put('newEmail', newEmail));
        return ack(MESSAGE_CHANGED);
    }

    private static String languageOf(PW_Login_Challenge__c change) {
        return change.PW_Contact__r?.PW_Preferred_Language__c;
    }

    // Used, with the new address cleared: it is personal data and the change is over.
    private static PW_Login_Challenge__c closed(PW_Login_Challenge__c change) {
        change.PW_Consumed__c = true;
        change.PW_New_Email__c = null;
        return change;
    }

    private static PW_EmailChangeAckDto ack(String messageKey) {
        PW_EmailChangeAckDto answer = new PW_EmailChangeAckDto();
        answer.messageKey = messageKey;
        return answer;
    }

    // The one answer for every key that does not work.
    private static PW_Exception refused() {
        return PW_Exception.validation(LABEL_LINK_EXPIRED, 'The email change link cannot be used');
    }

    // Emails go out after this request saves, from a job that holds the raw key until then.
    private static void mail(Letter letter) {
        if (String.isBlank(letter.toAddress)) {
            return;
        }
        if (Limits.getQueueableJobs() >= Limits.getLimitQueueableJobs()) {
            PW_ErrorLog.log(LOG_SOURCE, 'No job was left to send an email change email', PW_ErrorLog.SEVERITY_ERROR);
            return;
        }
        System.enqueueJob(new Mail(new List<Letter>{ letter }));
    }

    private static Datetime now() {
        return nowOverride ?? Datetime.now();
    }

    /**
     * The link in an email change email: the portal address, the confirm path, and the key after
     * "#link=", which a browser never sends to a server.
     * @param portalBase the portal's address
     * @param key the raw key
     * @return the link
     */
    @TestVisible
    private static String confirmUrl(String portalBase, String key) {
        return portalBase.removeEnd('/') + CONFIRM_PATH + '#' + PW_MagicLinkService.LINK_FRAGMENT + '=' + key;
    }

    /**
     * One email change email, to the plain address the step names (the new address is on no
     * record yet, and the "changed" notice goes to the old one), written in the person's language.
     * Its link is a secret merge value (RT-18): Messaging puts it only in the email it hands to
     * Salesforce, never in the Message it logs.
     */
    @TestVisible
    private class Letter {
        private final String templateKey;
        private final String toAddress;
        private final Id contactId;
        private String language;
        private final Map<String, String> mergeValues = new Map<String, String>();
        private String linkName;
        private String linkKey;

        Letter(String templateKey, String toAddress, Id contactId) {
            this.templateKey = templateKey;
            this.toAddress = toAddress;
            this.contactId = contactId;
        }

        Letter writtenIn(String preferredLanguage) {
            language = SEND_LANGUAGES.contains(preferredLanguage) ? preferredLanguage : null;
            return this;
        }

        Letter put(String name, String value) {
            mergeValues.put(name, value);
            return this;
        }

        Letter link(String name, String key) {
            linkName = name;
            linkKey = key;
            return put('minutes', String.valueOf(CHANGE_MINUTES));
        }

        // The send, or null when it carries a link and the portal address is unknown.
        PW_TemplatedSendDto toSend(String portalBase) {
            Map<String, String> values = mergeValues.clone();
            if (linkName != null) {
                if (String.isBlank(portalBase)) {
                    return null;
                }
                values.put(linkName, confirmUrl(portalBase, linkKey));
            }
            PW_TemplatedSendDto send = new PW_TemplatedSendDto();
            send.emailAddress = toAddress;
            send.templateKey = templateKey;
            send.relatedRecordId = contactId;
            send.language = language;
            send.mergeValues = values;
            return send;
        }
    }

    /**
     * Hands email change emails to Messaging after the request that made them saved. Problems are
     * logged by kind and count only: never an address or a key.
     */
    @TestVisible
    private class Mail implements Queueable {
        private final List<Letter> letters;

        Mail(List<Letter> letters) {
            this.letters = letters;
        }

        /**
         * Builds the sends and hands them to Messaging.
         * @param context the job context
         */
        public void execute(QueueableContext context) {
            System.attachFinalizer(new PW_JobFinalizer(LOG_SOURCE + '.Mail'));
            String portalBase = PW_MagicLinkService.portalBaseUrl();
            List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
            List<PW_ErrorLog.Entry> problems = new List<PW_ErrorLog.Entry>();
            for (Letter letter : letters) {
                PW_TemplatedSendDto send = letter.toSend(portalBase);
                if (send == null) {
                    problems.add(
                        new PW_ErrorLog.Entry(
                            LOG_SOURCE,
                            'The portal address is unknown, so an email change email was not sent. Set Portal Address in Portwood Settings, or activate the portal site.',
                            PW_ErrorLog.SEVERITY_ERROR
                        )
                    );
                } else {
                    sends.add(send);
                }
            }
            if (!sends.isEmpty()) {
                for (PW_RecordResultDto result : PW_MessagingServices.sends().sendTemplated(sends)) {
                    if (result.success != true) {
                        problems.add(
                            new PW_ErrorLog.Entry(
                                LOG_SOURCE,
                                'Messaging did not queue an email change email: ' + result.errorKey,
                                PW_ErrorLog.SEVERITY_WARNING
                            )
                        );
                    }
                }
            }
            if (!problems.isEmpty()) {
                PW_ErrorLog.log(problems);
            }
        }
    }
}
