/**
 * Settles the Contacts the public form makes (A41: RT-34, and the INT-010 note that coordinators
 * could not see applicants). It runs from the Application Submitted handler as the Automated Process
 * user, before auto-approval. Each Contact the Apply page made (no Account yet, created by whoever
 * created the application) gets its household through People.assignHouseholds, which the form held
 * back so a known and an unknown email cost the guest the same work. It and its household Account get
 * the owner Portwood Settings names (Household Owner, else the form's owner; never the site guest,
 * and never the site's default owner as a fallback), and Chapters.queueSharing shares it with staff
 * (A15). A Contact a duplicate rule chose was made by someone else and is never touched.
 */
public inherited sharing class PW_IntakeApplicationsNewApplicants {
    private static final String SETTINGS_RECORD = 'Default';
    private static final String LOG_SOURCE = 'PW_IntakeApplicationsNewApplicants';
    @TestVisible
    private static PW_Settings__mdt settings = PW_Settings__mdt.getInstance(SETTINGS_RECORD);

    /**
     * Gives each Contact the public form made for these applications its household, its owner, and
     * staff sharing (A41).
     * @param applicationIds applications that were just submitted
     * @return how many Contacts were settled
     */
    public static Integer settle(Set<Id> applicationIds) {
        Map<Id, Id> formOwnerByContact = new Map<Id, Id>();
        for (PW_Application__c application : [
            SELECT CreatedById, PW_Contact__c, PW_Contact__r.CreatedById, PW_Intake_Form__r.OwnerId
            FROM PW_Application__c
            WHERE Id IN :applicationIds AND PW_Source__c = 'Portal' AND PW_Contact__r.AccountId = NULL
            WITH SYSTEM_MODE
        ]) {
            if (application.PW_Contact__r.CreatedById == application.CreatedById) {
                formOwnerByContact.put(application.PW_Contact__c, application.PW_Intake_Form__r.OwnerId);
            }
        }
        if (formOwnerByContact.isEmpty()) {
            return 0;
        }
        List<Id> contactIds = new List<Id>(formOwnerByContact.keySet());
        PW_PeopleServices.households().assignHouseholds(contactIds);
        giveOwners(formOwnerByContact);
        PW_ChaptersServices.sharing().queueSharing(contactIds);
        return contactIds.size();
    }

    // Contacts first, then their Accounts: one statement for both, because a mixed list saves its
    // types in chunks.
    private static void giveOwners(Map<Id, Id> formOwnerByContact) {
        Map<Id, Id> ownerByContact = ownersFor(formOwnerByContact);
        List<Contact> people = new List<Contact>();
        List<Account> households = new List<Account>();
        for (Contact person : [
            SELECT Id, AccountId
            FROM Contact
            WHERE Id IN :ownerByContact.keySet()
            WITH SYSTEM_MODE
        ]) {
            Id ownerId = ownerByContact.get(person.Id);
            people.add(new Contact(Id = person.Id, OwnerId = ownerId));
            if (person.AccountId != null) {
                households.add(new Account(Id = person.AccountId, OwnerId = ownerId));
            }
        }
        List<SObject> changes = new List<SObject>();
        changes.addAll(people);
        changes.addAll(households);
        if (!changes.isEmpty()) {
            Database.update(changes, AccessLevel.SYSTEM_MODE);
        }
    }

    // Household Owner when it names an active staff user, else each form's owner when that is one;
    // a Contact with neither keeps its owner, and the gap is logged.
    private static Map<Id, Id> ownersFor(Map<Id, Id> formOwnerByContact) {
        String username = settings?.PW_Household_Owner__c?.trim();
        Map<Id, String> staff = activeStaff(username, new Set<Id>(formOwnerByContact.values()));
        Id settingsOwnerId;
        for (Id staffId : staff.keySet()) {
            settingsOwnerId = staff.get(staffId) == username ? staffId : settingsOwnerId;
        }
        Set<Id> staffIds = staff.keySet();
        Map<Id, Id> ownerByContact = new Map<Id, Id>();
        for (Id contactId : formOwnerByContact.keySet()) {
            Id formOwnerId = formOwnerByContact.get(contactId);
            Id ownerId = settingsOwnerId ?? (staffIds.contains(formOwnerId) ? formOwnerId : null);
            if (ownerId != null) {
                ownerByContact.put(contactId, ownerId);
            }
        }
        if (ownerByContact.size() < formOwnerByContact.size()) {
            PW_ErrorLog.log(
                LOG_SOURCE,
                (formOwnerByContact.size() - ownerByContact.size()) +
                    ' new applicants kept their owner: neither Household Owner nor the form\'s owner is an active staff user',
                PW_ErrorLog.SEVERITY_WARNING
            );
        }
        return ownerByContact;
    }

    // Active staff users among the Household Owner username and the forms' owners (a queue owner
    // matches no user), by Id, with their usernames; never a guest or portal user.
    private static Map<Id, String> activeStaff(String username, Set<Id> ownerIds) {
        Map<Id, String> usernameById = new Map<Id, String>();
        for (User staff : [
            SELECT Id, Username
            FROM User
            WHERE (Username = :username OR Id IN :ownerIds) AND IsActive = TRUE AND UserType = 'Standard'
            WITH SYSTEM_MODE
            LIMIT 1000
        ]) {
            usernameById.put(staff.Id, staff.Username);
        }
        return usernameById;
    }
}
