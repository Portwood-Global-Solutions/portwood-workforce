/**
 * Reads for the Households part of the People service (People.assignHouseholds, A15): volunteers
 * with no Account, the Household Owner user, the business Account record types (Person Account
 * orgs), and NPSP's account model setting. The caller names the access level:
 * PW_PeopleHouseholdsSystem and PW_HouseholdJob read in system mode, and say why in their headers.
 * Every query is fixed text with bind values; nothing is built from input.
 */
public inherited sharing class PW_PeopleHouseholdsSelector {
    private static final String VOLUNTEERS_WITHOUT_ACCOUNT = 'SELECT Id, LastName FROM Contact WHERE AccountId = NULL AND PW_Volunteer_Status__c != NULL';
    private static final String USER_NAMED = 'SELECT Id, IsActive, UserRoleId FROM User WHERE Username = :username LIMIT 1';
    // Read as text: IsPersonType exists only in orgs with Person Accounts.
    private static final String BUSINESS_ACCOUNT_RECORD_TYPES =
        'SELECT Id FROM RecordType' +
        ' WHERE SobjectType = :objectName AND IsActive = TRUE AND IsPersonType = FALSE' +
        ' ORDER BY DeveloperName';
    // NPSP's Contacts and Orgs Settings, read as text so Portwood never refers to an NPSP type
    // (standing rule 5). Call it only after a describe shows the object exists.
    private static final String NPSP_ACCOUNT_MODEL =
        'SELECT npe01__Account_Processor__c FROM npe01__Contacts_And_Orgs_Settings__c' +
        ' WHERE SetupOwnerId = :orgId LIMIT 1';

    private final AccessLevel mode;

    /**
     * A selector that reads with the given access.
     * @param mode AccessLevel.SYSTEM_MODE for system work, else AccessLevel.USER_MODE
     */
    public PW_PeopleHouseholdsSelector(AccessLevel mode) {
        this.mode = mode;
    }

    /**
     * The given Contacts that have a Volunteer Status and no Account.
     * @param contactIds the Contacts to look at
     * @return those of them that need a household, with Id and LastName
     */
    public List<Contact> volunteersWithoutAccount(Set<Id> contactIds) {
        return (List<Contact>) Database.queryWithBinds(
            VOLUNTEERS_WITHOUT_ACCOUNT + ' AND Id IN :contactIds',
            new Map<String, Object>{ 'contactIds' => contactIds },
            mode
        );
    }

    /**
     * Every Contact that has a Volunteer Status and no Account, for the nightly job.
     * @return the query locator
     */
    public Database.QueryLocator everyVolunteerWithoutAccount() {
        return Database.getQueryLocatorWithBinds(VOLUNTEERS_WITHOUT_ACCOUNT, new Map<String, Object>(), mode);
    }

    /**
     * The user with a username, to check the Household Owner setting.
     * @param username the username
     * @return the user with Id, IsActive, and UserRoleId, or null when there is none
     */
    public User userNamed(String username) {
        List<User> found = (List<User>) Database.queryWithBinds(
            USER_NAMED,
            new Map<String, Object>{ 'username' => username },
            mode
        );
        return found.isEmpty() ? null : found[0];
    }

    /**
     * The active business (non-person) Account record types, by API name. Only call it when the
     * org has Person Accounts: RecordType.IsPersonType exists only there.
     * @return the record types, with Id
     */
    public List<SObject> businessAccountRecordTypes() {
        return Database.queryWithBinds(
            BUSINESS_ACCOUNT_RECORD_TYPES,
            new Map<String, Object>{ 'objectName' => 'Account' },
            mode
        );
    }

    /**
     * NPSP's org-wide Account Model (npe01__Account_Processor__c). Only call it when NPSP's
     * Contacts and Orgs Settings object exists.
     * @return the setting rows: none when NPSP keeps no org-wide row
     */
    public List<SObject> npspAccountModel() {
        return Database.queryWithBinds(
            NPSP_ACCOUNT_MODEL,
            new Map<String, Object>{ 'orgId' => UserInfo.getOrganizationId() },
            mode
        );
    }
}
