/**
 * Record access for the Profile part of the PortalIdentity service: the signed-in volunteer's own
 * Contact, and the setup records behind portal users in large org mode.
 *
 * Why system mode and without sharing: the portal guest user holds no object or field permissions
 * (by design, see the guest-safe endpoint standards), yet a signed-in volunteer must read and save
 * their own contact details. Every Contact read and write here is filtered to the one Contact Id
 * the caller passes, which `PW_PortalIdentityProfileService` takes only from the identity
 * `PW_IdentityResolver` resolved, never from the request. Saves set only the fields the volunteer
 * may change.
 *
 * Staff never get more than they may see: `createPortalUsers` reads Contacts in user mode first
 * (`PW_PortalIdentityProfileSelector`), and only then reads and saves here the setup records no
 * Portwood permission set grants (Users, the portal profile, and the portal access assignments),
 * for exactly those Contacts. The profile must carry an Experience Cloud license, so no internal
 * user can be made here, and only the two packaged portal access names are ever assigned.
 */
public without sharing class PW_PortalIdentityProfileSystem {
    /** The permission set group every portal user gets. */
    public static final String PORTAL_GROUP = 'PW_Volunteer_Portal';
    /** The permission set that makes a portal user a member of the portal site. */
    public static final String PORTAL_MEMBER_SET = 'PW_Portal_Member';
    /** Profile user types that carry an Experience Cloud license. */
    public static final Set<String> PORTAL_USER_TYPES = new Set<String>{
        'CspLitePortal',
        'CustomerSuccess',
        'PowerCustomerSuccess',
        'PowerPartner'
    };

    private static final Integer MAX_ROWS = 200;
    private static final String LABEL_EMAIL_TAKEN = 'PW_Error_Idn_Email_Taken';
    private static final String LABEL_FEATURE_OFF = 'PW_Error_Feature_Off';
    private static final String LOG_SOURCE = 'PW_PortalIdentityProfileSystem';

    /**
     * Reads one volunteer's contact details.
     * @param contactId the resolved identity's Contact
     * @return the Contact, or null when it no longer exists
     */
    public static Contact profileOf(Id contactId) {
        List<Contact> found = [
            SELECT
                Id,
                Name,
                FirstName,
                LastName,
                Email,
                Phone,
                MailingCity,
                MailingPostalCode,
                PW_Emergency_Contact_Name__c,
                PW_Emergency_Contact_Phone__c,
                PW_Preferred_Language__c
            FROM Contact
            WHERE Id = :contactId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        return found.isEmpty() ? null : found[0];
    }

    /**
     * Reads the volunteer's Contact and up to two other Contacts that use an email address, in one
     * query, so a save can tell whether a new address belongs to someone else.
     * @param contactId the resolved identity's Contact
     * @param normalizedEmail the address to look for, trimmed and lowercase
     * @return the matching Contacts, with Id and Email
     */
    public static List<Contact> selfAndEmailOwners(Id contactId, String normalizedEmail) {
        return [
            SELECT Id, Email
            FROM Contact
            WHERE Id = :contactId OR Email = :normalizedEmail
            WITH SYSTEM_MODE
            ORDER BY Id
            LIMIT 3
        ];
    }

    /**
     * Saves the volunteer's own contact details.
     * @param changed a Contact with its Id and only the fields the volunteer may change
     */
    public static void saveProfile(Contact changed) {
        Database.update(changed, AccessLevel.SYSTEM_MODE);
    }

    /**
     * Finds which Contacts already have a portal user.
     * @param contactIds Contacts the running user may see
     * @return the Contact Ids that have a User
     */
    public static Set<Id> contactsWithUsers(Set<Id> contactIds) {
        Set<Id> withUsers = new Set<Id>();
        for (User portalUser : [
            SELECT ContactId
            FROM User
            WHERE ContactId IN :contactIds
            WITH SYSTEM_MODE
            LIMIT :MAX_ROWS
        ]) {
            withUsers.add(portalUser.ContactId);
        }
        return withUsers;
    }

    /**
     * Finds the profile new portal users get: the one named in Portal User Profile, or the portal
     * site's self-registration profile when the setting is blank. Only a profile with an Experience
     * Cloud license counts.
     * @param profileName the setting's value, or blank
     * @param siteName the portal site's name
     * @return the profile Id, or null when there is no such profile
     */
    public static Id portalProfileId(String profileName, String siteName) {
        if (String.isNotBlank(profileName)) {
            List<Profile> named = [
                SELECT Id
                FROM Profile
                WHERE Name = :profileName AND UserType IN :PORTAL_USER_TYPES
                WITH SYSTEM_MODE
                LIMIT 1
            ];
            return named.isEmpty() ? null : named[0].Id;
        }
        List<Network> sites = [SELECT SelfRegProfileId FROM Network WHERE Name = :siteName WITH SYSTEM_MODE LIMIT 1];
        return sites.isEmpty() ? null : sites[0].SelfRegProfileId;
    }

    /**
     * Builds an unsaved portal user for a Contact, in the Contact's language.
     * @param person a Contact with FirstName, LastName, Email, and PW_Preferred_Language__c
     * @param profileId a profile from `portalProfileId`
     * @return the unsaved User
     */
    public static User newPortalUser(Contact person, Id profileId) {
        String first = String.isBlank(person.FirstName) ? '' : person.FirstName;
        Boolean spanish = person.PW_Preferred_Language__c == 'es';
        return new User(
            ContactId = person.Id,
            ProfileId = profileId,
            FirstName = person.FirstName,
            LastName = person.LastName,
            Email = person.Email.trim(),
            Username = usernameFor(person),
            Alias = ('pw' + first.left(1) + person.LastName).replaceAll('[^A-Za-z0-9]', '').left(8),
            CommunityNickname = (first + ' ' + person.LastName.left(1)).trim().left(30) +
                ' ' +
                PW_Digest.randomDigits(6),
            TimeZoneSidKey = UserInfo.getTimeZone().getID(),
            LocaleSidKey = spanish ? 'es_US' : 'en_US',
            LanguageLocaleKey = spanish ? 'es' : 'en_US',
            EmailEncodingKey = 'UTF-8'
        );
    }

    /**
     * The username a Contact's portal user gets. Usernames are unique across every Salesforce org,
     * so the org's Id is added to the address.
     * @param person a Contact with Email
     * @return the username
     */
    public static String usernameFor(Contact person) {
        return PW_Digest.normalizeEmail(person.Email) +
            '.' +
            String.valueOf(UserInfo.getOrganizationId()).left(15).toLowerCase();
    }

    /**
     * Saves new portal users, each on its own, so one bad row never fails the rest, then gives the
     * saved ones portal access in a job. Each User must name a Contact and a profile from
     * `portalProfileId`. Rows that cannot be saved are logged.
     * @param users unsaved Users
     * @return for each User's Contact, null when saved, else the label key of what went wrong
     */
    public static Map<Id, String> insertUsers(List<User> users) {
        requireContactAndProfile(users);
        Map<Id, String> errorKeyByContact = new Map<Id, String>();
        if (users.isEmpty()) {
            return errorKeyByContact;
        }
        Set<Id> savedUserIds = new Set<Id>();
        List<PW_ErrorLog.Entry> failures = new List<PW_ErrorLog.Entry>();
        List<Database.SaveResult> saves = Database.insert(users, false, AccessLevel.SYSTEM_MODE);
        for (Integer index = 0; index < saves.size(); index++) {
            String errorKey = null;
            if (saves[index].isSuccess()) {
                savedUserIds.add(saves[index].getId());
            } else {
                Database.Error error = saves[index].getErrors()[0];
                StatusCode status = error.getStatusCode();
                errorKey = errorKeyFor(error);
                failures.add(
                    new PW_ErrorLog.Entry(
                        LOG_SOURCE,
                        'A portal user was not made: ' + status,
                        PW_ErrorLog.SEVERITY_WARNING
                    )
                );
            }
            errorKeyByContact.put(users[index].ContactId, errorKey);
        }
        if (!failures.isEmpty()) {
            PW_ErrorLog.log(failures);
        }
        grantPortalAccessLater(savedUserIds);
        return errorKeyByContact;
    }

    // A taken username is a taken email. A profile Salesforce will not use for new users (a
    // standard external profile while the org does not allow them) means portal users are not
    // set up yet. Anything else is unexpected.
    @TestVisible
    private static String errorKeyFor(Database.Error error) {
        if (error.getStatusCode() == StatusCode.DUPLICATE_USERNAME) {
            return LABEL_EMAIL_TAKEN;
        }
        Boolean profileRefused =
            error.getStatusCode() == StatusCode.FIELD_INTEGRITY_EXCEPTION && error.getFields().contains('ProfileId');
        return profileRefused ? LABEL_FEATURE_OFF : PW_Exception.LABEL_UNEXPECTED;
    }

    private static void requireContactAndProfile(List<User> users) {
        for (User portalUser : users) {
            if (portalUser.ContactId == null || portalUser.ProfileId == null) {
                throw new PW_Exception('A portal user needs a Contact and a portal profile');
            }
        }
    }

    /**
     * Gives new portal users the portal's access after they are saved, in its own transaction, so
     * the request that made them saves only the Users.
     * @param userIds the new Users
     */
    public static void grantPortalAccessLater(Set<Id> userIds) {
        if (!userIds.isEmpty()) {
            System.enqueueJob(new PortalAccess(userIds));
        }
    }

    /**
     * Assigns the portal permission set group and the portal member permission set to new portal
     * users. Rows that cannot be saved, for example when the portal package is not installed, are
     * logged and skipped.
     */
    public class PortalAccess implements Queueable {
        private final Set<Id> userIds;

        /**
         * Builds the job.
         * @param userIds the new portal Users
         */
        public PortalAccess(Set<Id> userIds) {
            this.userIds = userIds;
        }

        /**
         * Saves the assignments.
         * @param context the job context
         */
        public void execute(QueueableContext context) {
            System.attachFinalizer(new PW_JobFinalizer(LOG_SOURCE + '.PortalAccess'));
            List<User> portalUsers = [
                SELECT Id
                FROM User
                WHERE Id IN :userIds AND ContactId != NULL AND Profile.UserType IN :PORTAL_USER_TYPES
                WITH SYSTEM_MODE
                LIMIT :MAX_ROWS
            ];
            if (!portalUsers.isEmpty()) {
                logFailures(Database.insert(accessFor(portalUsers), false, AccessLevel.SYSTEM_MODE));
            }
        }

        // The portal group and member set for each user, unsaved; none when the portal package
        // is not installed.
        @TestVisible
        private List<PermissionSetAssignment> accessFor(List<User> portalUsers) {
            List<PermissionSetAssignment> assignments = new List<PermissionSetAssignment>();
            for (PermissionSetGroup portalGroup : [
                SELECT Id
                FROM PermissionSetGroup
                WHERE DeveloperName = :PORTAL_GROUP
                WITH SYSTEM_MODE
                LIMIT 1
            ]) {
                for (User portalUser : portalUsers) {
                    assignments.add(
                        new PermissionSetAssignment(AssigneeId = portalUser.Id, PermissionSetGroupId = portalGroup.Id)
                    );
                }
            }
            for (PermissionSet memberSet : [
                SELECT Id
                FROM PermissionSet
                WHERE Name = :PORTAL_MEMBER_SET AND IsOwnedByProfile = FALSE
                WITH SYSTEM_MODE
                LIMIT 1
            ]) {
                for (User portalUser : portalUsers) {
                    assignments.add(
                        new PermissionSetAssignment(AssigneeId = portalUser.Id, PermissionSetId = memberSet.Id)
                    );
                }
            }
            return assignments;
        }

        @TestVisible
        private void logFailures(List<Database.SaveResult> results) {
            List<PW_ErrorLog.Entry> entries = new List<PW_ErrorLog.Entry>();
            for (Database.SaveResult result : results) {
                if (!result.isSuccess()) {
                    entries.add(
                        new PW_ErrorLog.Entry(
                            LOG_SOURCE,
                            'A portal user could not get portal access: ' + result.getErrors()[0].getStatusCode(),
                            PW_ErrorLog.SEVERITY_WARNING
                        )
                    );
                }
            }
            if (!entries.isEmpty()) {
                PW_ErrorLog.log(entries);
            }
        }
    }
}
