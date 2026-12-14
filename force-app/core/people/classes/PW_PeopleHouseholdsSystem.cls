/**
 * Gives volunteers with no Account a household Account of their own (People.assignHouseholds,
 * A15). Salesforce makes a Contact with no Account private, and no share can reach it, so staff
 * can be given access to a volunteer only once they have an Account. Each volunteer gets one
 * "{LastName} Household" Account, owned by the Household Owner setting. Never one shared Account:
 * over 10,000 Contacts on one Account lock and slow every save.
 *
 * Skipped when Make Households is off, or when NPSP gives Contacts their Accounts, found through a
 * describe of its settings and a query written as text, never a reference to an NPSP type
 * (standing rule 5). With Person Accounts, Portwood's Contacts are still plain Contacts with no
 * Account, so they get a household too, saved with the org's business Account record type; a
 * person account already has its Account and is never touched.
 *
 * Why system mode and without sharing: portal sign-ups create Contacts as the site guest user, who
 * holds no object permissions, and the nightly PW_HouseholdJob must reach every volunteer with no
 * Account, each of whom only their owner can see. Only PW_PeopleHouseholdsService calls this class.
 * It reads only the Contacts it is given, keeps those with a Volunteer Status and no Account, makes
 * one Account for each, and sets that Contact's Account and Manages Household. It answers a count,
 * never records.
 */
public without sharing class PW_PeopleHouseholdsSystem {
    @TestVisible
    private static final String SOURCE = 'PW_PeopleHouseholdsSystem';
    private static final String SETTINGS_RECORD = 'Default';
    private static final String HOUSEHOLD_SUFFIX = ' Household';
    private static final String GUEST_USER_TYPE = 'Guest';

    /** Settings used instead of the Default record, for tests. */
    @TestVisible
    private static PW_Settings__mdt settingsOverride;
    /** Says whether the running user is the site guest, for tests. */
    @TestVisible
    private static Boolean guestOverride;
    /** How this org gives Contacts their Accounts; tests put a double here. */
    @TestVisible
    private static OrgModel orgModel = new OrgModel();

    private static final Map<String, User> OWNERS_BY_USERNAME = new Map<String, User>();

    /**
     * Says whether Portwood makes household Accounts in this org: Make Households is on, and NPSP
     * does not give Contacts their Accounts.
     * @return true when households are made here
     */
    public static Boolean appliesToThisOrg() {
        return makeHouseholds() && !orgModel.npspGivesAccounts();
    }

    /**
     * Gives each of the Contacts that has a Volunteer Status and no Account a household Account of
     * its own. A household that cannot be saved is logged and left for the nightly job.
     * @param contactIds up to 200 Contacts
     * @return how many Contacts were given an Account
     */
    public static Integer assign(Set<Id> contactIds) {
        if (contactIds == null || contactIds.isEmpty() || !appliesToThisOrg()) {
            return 0;
        }
        PW_PeopleHouseholdsSelector selector = new PW_PeopleHouseholdsSelector(AccessLevel.SYSTEM_MODE);
        List<Contact> people = selector.volunteersWithoutAccount(contactIds);
        if (people.isEmpty()) {
            return 0;
        }
        Id ownerId = householdOwnerId(selector);
        return ownerId == null ? 0 : giveHouseholds(people, ownerId);
    }

    private static Boolean makeHouseholds() {
        PW_Settings__mdt settings = settings();
        return settings == null || settings.PW_Make_Households__c == true;
    }

    private static PW_Settings__mdt settings() {
        return settingsOverride != null ? settingsOverride : PW_Settings__mdt.getInstance(SETTINGS_RECORD);
    }

    private static Boolean runningAsGuest() {
        return guestOverride != null ? guestOverride : UserInfo.getUserType() == GUEST_USER_TYPE;
    }

    // The Household Owner setting names an active user with a role; blank means the running user,
    // unless that is the site guest, who may not own records.
    private static Id householdOwnerId(PW_PeopleHouseholdsSelector selector) {
        String username = settings()?.PW_Household_Owner__c?.trim();
        if (String.isBlank(username)) {
            if (runningAsGuest()) {
                logBadOwner('is blank, and the site guest user cannot own the household Accounts');
                return null;
            }
            return UserInfo.getUserId();
        }
        if (!OWNERS_BY_USERNAME.containsKey(username)) {
            OWNERS_BY_USERNAME.put(username, selector.userNamed(username));
        }
        User owner = OWNERS_BY_USERNAME.get(username);
        if (owner == null || !owner.IsActive || owner.UserRoleId == null) {
            logBadOwner('must name an active user with a role');
            return null;
        }
        return owner.Id;
    }

    private static void logBadOwner(String problem) {
        PW_ErrorLog.log(
            SOURCE,
            PW_Exception.LABEL_VALIDATION +
                ': the Household Owner setting (PW_Settings__mdt.PW_Household_Owner__c) ' +
                problem +
                '. No household Accounts were made.',
            PW_ErrorLog.SEVERITY_ERROR
        );
    }

    @TestVisible
    private static Integer giveHouseholds(List<Contact> people, Id ownerId) {
        Id recordTypeId = orgModel.householdRecordTypeId();
        List<Account> households = new List<Account>();
        for (Contact person : people) {
            Account household = new Account(
                Name = person.LastName + HOUSEHOLD_SUFFIX,
                OwnerId = ownerId,
                PW_Is_Household__c = true
            );
            if (recordTypeId != null) {
                // Set by name: Account has no RecordTypeId field in an org without Account record types.
                household.put('RecordTypeId', recordTypeId);
            }
            households.add(household);
        }
        List<PW_ErrorLog.Entry> problems = new List<PW_ErrorLog.Entry>();
        List<Database.SaveResult> saved = Database.insert(households, dmlOptions(), AccessLevel.SYSTEM_MODE);
        List<Contact> moves = new List<Contact>();
        for (Integer i = 0; i < people.size(); i++) {
            if (saved[i].isSuccess()) {
                moves.add(new Contact(Id = people[i].Id, AccountId = households[i].Id, PW_Manages_Household__c = true));
            } else {
                problems.add(problem('The household Account was not saved', saved[i], people[i].Id));
            }
        }
        Integer given = moveIntoHouseholds(moves, problems);
        PW_ErrorLog.log(problems);
        return given;
    }

    // A Contact that cannot be moved has its new Account removed, so no empty household is left
    // behind for the nightly job to make again.
    @TestVisible
    private static Integer moveIntoHouseholds(List<Contact> moves, List<PW_ErrorLog.Entry> problems) {
        if (moves.isEmpty()) {
            return 0;
        }
        Integer given = 0;
        List<Account> unused = new List<Account>();
        List<Database.SaveResult> saved = Database.update(moves, dmlOptions(), AccessLevel.SYSTEM_MODE);
        for (Integer i = 0; i < moves.size(); i++) {
            if (saved[i].isSuccess()) {
                given++;
            } else {
                unused.add(new Account(Id = moves[i].AccountId));
                problems.add(problem('The Contact was not moved into its household', saved[i], moves[i].Id));
            }
        }
        if (!unused.isEmpty()) {
            Database.delete(unused, false, AccessLevel.SYSTEM_MODE);
        }
        return given;
    }

    // Partial success, so one Contact's problem never blocks the others (or a portal sign-up), and
    // duplicate rules that only alert do not stop a household with a common last name.
    private static Database.DMLOptions dmlOptions() {
        Database.DMLOptions options = new Database.DMLOptions();
        options.optAllOrNone = false;
        options.duplicateRuleHeader.allowSave = true;
        return options;
    }

    private static PW_ErrorLog.Entry problem(String what, Database.SaveResult result, Id contactId) {
        List<String> messages = new List<String>();
        for (Database.Error error : result.getErrors()) {
            messages.add(String.valueOf(error.getStatusCode()) + ': ' + error.getMessage());
        }
        return new PW_ErrorLog.Entry(SOURCE, what + ': ' + String.join(messages, '; '), PW_ErrorLog.SEVERITY_ERROR)
            .withContext(contactId);
    }

    /**
     * Picks the household record type from the active business record types: the only one, else
     * the running user's default if it is one of them, else the first.
     * @param business the active business Account record types, by API name
     * @param userDefaults the running user's default Account record type
     * @return the record type, or null when there is none, which leaves the default
     */
    @TestVisible
    private static Id chooseRecordType(List<Id> business, Set<Id> userDefaults) {
        if (business.isEmpty()) {
            return null;
        }
        for (Id recordTypeId : business) {
            if (userDefaults.contains(recordTypeId)) {
                return recordTypeId;
            }
        }
        return business[0];
    }

    /**
     * How this org gives Contacts their Accounts. Person Accounts are found through describe; NPSP
     * through a describe of its Contacts and Orgs Settings and then a query written as text, so
     * Portwood never refers to an NPSP type. Each answer is kept for the transaction.
     */
    public virtual inherited sharing class OrgModel {
        private final String npspSettings = 'npe01__Contacts_And_Orgs_Settings__c';
        private final String npspAccountModel = 'npe01__Account_Processor__c';
        private Boolean personAccounts;
        private Boolean npspAccounts;
        private Id recordTypeId;
        private Boolean recordTypeRead = false;

        /**
         * Says whether Person Accounts are on: Account has the IsPersonAccount field.
         * @return true with Person Accounts
         */
        public virtual Boolean hasPersonAccounts() {
            if (personAccounts == null) {
                personAccounts = Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED)
                    .fields.getMap()
                    .containsKey('ispersonaccount');
            }
            return personAccounts;
        }

        /**
         * Says whether NPSP gives Contacts their Accounts: its Contacts and Orgs Settings exist and
         * name an Account Model (Household Account, One-to-One, or Individual). With no org-wide
         * row NPSP uses Household Account, so that counts too.
         * @return true when NPSP's account model is on
         */
        public virtual Boolean npspGivesAccounts() {
            if (npspAccounts == null) {
                npspAccounts = readNpsp();
            }
            return npspAccounts;
        }

        /**
         * The record type a household Account is saved with. With Person Accounts, the active
         * business (non-person) Account record type, so a household is never made a person
         * account: the only one, else the running user's default if it is one of them, else the
         * first by API name. Null without Person Accounts, or with no business record type, which
         * leaves the default.
         * @return the record type Id, or null for the default
         */
        public virtual Id householdRecordTypeId() {
            if (!recordTypeRead) {
                recordTypeId = hasPersonAccounts() ? readBusinessRecordType() : null;
                recordTypeRead = true;
            }
            return recordTypeId;
        }

        private Id readBusinessRecordType() {
            List<SObject> found = new PW_PeopleHouseholdsSelector(AccessLevel.SYSTEM_MODE).businessAccountRecordTypes();
            List<Id> business = new List<Id>();
            for (SObject recordType : found) {
                business.add(recordType.Id);
            }
            List<Schema.RecordTypeInfo> infos = Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED)
                .getRecordTypeInfos();
            Set<Id> userDefaults = new Set<Id>();
            for (Schema.RecordTypeInfo info : infos) {
                if (info.isDefaultRecordTypeMapping()) {
                    userDefaults.add(info.getRecordTypeId());
                }
            }
            return chooseRecordType(business, userDefaults);
        }

        private Boolean readNpsp() {
            Schema.DescribeSObjectResult settings = describeOrNull(npspSettings);
            if (settings == null || !settings.fields.getMap().containsKey(npspAccountModel)) {
                return false;
            }
            List<SObject> rows = new PW_PeopleHouseholdsSelector(AccessLevel.SYSTEM_MODE).npspAccountModel();
            return rows.isEmpty() || String.isNotBlank((String) rows[0].get(npspAccountModel));
        }

        private Schema.DescribeSObjectResult describeOrNull(String objectName) {
            try {
                return Schema.describeSObjects(new List<String>{ objectName }, SObjectDescribeOptions.DEFERRED)[0];
            } catch (InvalidParameterValueException notInThisOrg) {
                return null;
            }
        }
    }
}
