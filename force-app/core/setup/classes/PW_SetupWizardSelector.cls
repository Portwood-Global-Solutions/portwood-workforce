/**
 * Every query for the Wizard part of the Setup service (Set up Portwood). Queries run in user mode
 * with bind variables, so an admin reads only what their access allows. Methods are virtual so the
 * service's tests can stand in for setup records a test cannot create (the portal site, org-wide
 * email addresses, and Portwood Settings values).
 */
public virtual inherited sharing class PW_SetupWizardSelector {
    /** Developer name of the one Portwood Settings record. */
    public static final String SETTINGS_RECORD = 'Default';
    /** Name of the Experience Cloud site (Network) that serves the portal. */
    public static final String PORTAL_SITE = 'PW_Volunteer_Portal';
    private static final String ACTIVE = 'Active';

    /**
     * Reads Portwood Settings from the cache, with no query.
     * @return the Default record, or null when there is none
     */
    public virtual PW_Settings__mdt defaultSettings() {
        return PW_Settings__mdt.getInstance(SETTINGS_RECORD);
    }

    /**
     * Reads every field of Portwood Settings, long text in full, so a save can deploy the record
     * again without losing any value. The field list comes from the object's describe, never from
     * input.
     * @return the Default record, or null when there is none
     */
    public virtual PW_Settings__mdt settingsForSave() {
        List<String> fieldNames = new List<String>{ 'MasterLabel' };
        fieldNames.addAll(settingsFieldNames());
        List<PW_Settings__mdt> rows = Database.queryWithBinds(
            'SELECT ' + String.join(fieldNames, ', ') + ' FROM PW_Settings__mdt WHERE DeveloperName = :name LIMIT 1',
            new Map<String, Object>{ 'name' => SETTINGS_RECORD },
            AccessLevel.USER_MODE
        );
        return rows.isEmpty() ? null : rows[0];
    }

    /**
     * Lists the API names of Portwood Settings' own fields.
     * @return the field names, sorted
     */
    public List<String> settingsFieldNames() {
        List<String> names = new List<String>();
        for (Schema.SObjectField field : Schema.SObjectType.PW_Settings__mdt.fields.getMap().values()) {
            String name = field.getDescribe().getName();
            if (name.endsWith('__c')) {
                names.add(name);
            }
        }
        names.sort();
        return names;
    }

    /**
     * Says whether any program is Active.
     * @return true when one is
     */
    public virtual Boolean hasActiveProgram() {
        return ![SELECT Id FROM PW_Program__c WHERE PW_Status__c = :ACTIVE WITH USER_MODE LIMIT 1].isEmpty();
    }

    /**
     * Says whether sample data is loaded: a program the sample data loader made.
     * @return true when one is there
     */
    public virtual Boolean hasSampleData() {
        return ![SELECT Id FROM PW_Program__c WHERE PW_Seed_Ref__c != NULL WITH USER_MODE LIMIT 1].isEmpty();
    }

    /**
     * Says whether any waiver template is Active.
     * @return true when one is
     */
    public virtual Boolean hasActiveWaiver() {
        return ![SELECT Id FROM PW_Waiver_Template__c WHERE PW_Status__c = :ACTIVE WITH USER_MODE LIMIT 1].isEmpty();
    }

    /**
     * Says whether the portal site is there. Network exists only once Digital Experiences is
     * turned on, so it is described and queried by name.
     * @return true when the portal site exists
     */
    public virtual Boolean hasPortalSite() {
        try {
            Schema.describeSObjects(new List<String>{ 'Network' }, SObjectDescribeOptions.DEFERRED);
        } catch (InvalidParameterValueException noDigitalExperiences) {
            return false;
        }
        List<SObject> sites = Database.queryWithBinds(
            'SELECT Id FROM Network WHERE Name = :name LIMIT 1',
            new Map<String, Object>{ 'name' => PORTAL_SITE },
            AccessLevel.USER_MODE
        );
        return !sites.isEmpty();
    }

    /**
     * Says whether an active user holds one of the named permission set groups.
     * @param groupNames the groups' API names
     * @return true when someone holds one
     */
    public virtual Boolean hasGroupAssignment(Set<String> groupNames) {
        return ![
                SELECT Id
                FROM PermissionSetAssignment
                WHERE PermissionSetGroup.DeveloperName IN :groupNames AND Assignee.IsActive = TRUE
                WITH USER_MODE
                LIMIT 1
            ]
            .isEmpty();
    }

    /**
     * Reads an org-wide email address by Id.
     * @param addressId the address's Id
     * @return the address, or null when it cannot be found
     */
    public virtual OrgWideEmailAddress senderAddress(Id addressId) {
        List<OrgWideEmailAddress> rows = [
            SELECT Id, Address
            FROM OrgWideEmailAddress
            WHERE Id = :addressId
            WITH USER_MODE
            LIMIT 1
        ];
        return rows.isEmpty() ? null : rows[0];
    }

    /**
     * Says whether an org-wide email address exists for an email.
     * @param address the email
     * @return true when it exists
     */
    public virtual Boolean hasSenderAddress(String address) {
        return ![SELECT Id FROM OrgWideEmailAddress WHERE Address = :address WITH USER_MODE LIMIT 1].isEmpty();
    }

    /**
     * Reads the active staff users among the given Ids. Portal and guest users are left out.
     * @param userIds the users
     * @return the active staff users
     */
    public List<User> activeStaffUsers(Set<Id> userIds) {
        return [
            SELECT Id
            FROM User
            WHERE Id IN :userIds AND IsActive = TRUE AND UserType = 'Standard'
            WITH USER_MODE
        ];
    }

    /**
     * Lists active staff users by name, at most 200.
     * @return the users with their name and email
     */
    public List<User> staffUsers() {
        return [
            SELECT Id, Name, Email
            FROM User
            WHERE IsActive = TRUE AND UserType = 'Standard'
            WITH USER_MODE
            ORDER BY Name
            LIMIT 200
        ];
    }

    /**
     * Reads which of the given permission set groups the given users hold.
     * @param userIds the users
     * @param groupNames the groups' API names
     * @return the assignments with the group's API name
     */
    public List<PermissionSetAssignment> groupsHeldBy(Set<Id> userIds, Set<String> groupNames) {
        return [
            SELECT AssigneeId, PermissionSetGroup.DeveloperName
            FROM PermissionSetAssignment
            WHERE AssigneeId IN :userIds AND PermissionSetGroup.DeveloperName IN :groupNames
            WITH USER_MODE
        ];
    }

    /**
     * Reads permission set groups by API name.
     * @param groupNames the groups' API names
     * @return the groups
     */
    public List<PermissionSetGroup> groupsByName(Set<String> groupNames) {
        return [SELECT Id, DeveloperName FROM PermissionSetGroup WHERE DeveloperName IN :groupNames WITH USER_MODE];
    }

    /**
     * Reads the assignments the given users already have to the given groups.
     * @param userIds the users
     * @param groupIds the groups
     * @return the assignments
     */
    public List<PermissionSetAssignment> groupAssignments(Set<Id> userIds, Set<Id> groupIds) {
        return [
            SELECT AssigneeId, PermissionSetGroupId
            FROM PermissionSetAssignment
            WHERE AssigneeId IN :userIds AND PermissionSetGroupId IN :groupIds
            WITH USER_MODE
        ];
    }

    /**
     * Lists the chapters the given users coordinate, at most 200.
     * @param userIds the users
     * @return the chapter Ids
     */
    public List<Id> chaptersCoordinatedBy(Set<Id> userIds) {
        return new List<Id>(
            new Map<Id, PW_Chapter__c>(
                    [SELECT Id FROM PW_Chapter__c WHERE PW_Coordinator__c IN :userIds WITH USER_MODE LIMIT 200]
                )
                .keySet()
        );
    }
}
