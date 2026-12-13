/**
 * TEMPORARY hand-written stub for the platform track. The generated PW_TestDataFactory (from the
 * score) replaces this file at merge and must keep these method signatures, which the platform
 * tests call.
 *
 * Every Apex test gets its records here; the Code Analyzer rule PW_TestRecordsFromFactoryOnly
 * flags record inserts in any other test class.
 */
@IsTest
public class PW_TestDataFactory {
    private static Integer sequence = 0;

    /**
     * Inserts Contacts with unique email addresses.
     * @param count how many
     * @return the inserted Contacts
     */
    public static List<Contact> createContacts(Integer count) {
        List<Map<Schema.SObjectField, Object>> rows = new List<Map<Schema.SObjectField, Object>>();
        for (Integer i = 0; i < count; i++) {
            rows.add(new Map<Schema.SObjectField, Object>());
        }
        return createContacts(rows);
    }

    /**
     * Inserts one Contact per row; each row sets fields over the defaults.
     * @param rows field values by field, one map per Contact
     * @return the inserted Contacts
     */
    public static List<Contact> createContacts(List<Map<Schema.SObjectField, Object>> rows) {
        List<Contact> records = new List<Contact>();
        for (Map<Schema.SObjectField, Object> row : rows) {
            Integer n = next();
            Contact record = new Contact(
                FirstName = 'Test',
                LastName = 'Volunteer ' + n,
                Email = 'volunteer' + n + '@example.org'
            );
            records.add((Contact) apply(record, row));
        }
        Database.insert(records, AccessLevel.SYSTEM_MODE);
        return records;
    }

    /**
     * Inserts Accounts.
     * @param count how many
     * @return the inserted Accounts
     */
    public static List<Account> createAccounts(Integer count) {
        List<Account> records = new List<Account>();
        for (Integer i = 0; i < count; i++) {
            records.add(new Account(Name = 'Test Organization ' + next()));
        }
        Database.insert(records, AccessLevel.SYSTEM_MODE);
        return records;
    }

    /**
     * Inserts Portal Sessions. Defaults: a new Contact, a random unique digest, Magic Link mode,
     * expiring in 30 days, not revoked.
     * @param rows field values by field, one map per session
     * @return the inserted sessions
     */
    public static List<PW_Portal_Session__c> createPortalSessions(List<Map<Schema.SObjectField, Object>> rows) {
        List<PW_Portal_Session__c> records = new List<PW_Portal_Session__c>();
        Id defaultContactId = needsContact(rows, PW_Portal_Session__c.PW_Contact__c) ? createContacts(1)[0].Id : null;
        for (Map<Schema.SObjectField, Object> row : rows) {
            PW_Portal_Session__c record = new PW_Portal_Session__c(
                PW_Contact__c = defaultContactId,
                PW_Session_Digest__c = PW_Digest.sha256Hex('session-' + next() + '-' + Crypto.getRandomLong()),
                PW_Mode__c = 'Magic Link',
                PW_Expires_At__c = Datetime.now().addDays(30),
                PW_Revoked__c = false
            );
            records.add((PW_Portal_Session__c) apply(record, row));
        }
        Database.insert(records, AccessLevel.SYSTEM_MODE);
        return records;
    }

    /**
     * Inserts Login Challenges. Defaults: no Contact, random unique digests, expiring in 15
     * minutes, no attempts, not consumed.
     * @param rows field values by field, one map per challenge
     * @return the inserted challenges
     */
    public static List<PW_Login_Challenge__c> createLoginChallenges(List<Map<Schema.SObjectField, Object>> rows) {
        List<PW_Login_Challenge__c> records = new List<PW_Login_Challenge__c>();
        for (Map<Schema.SObjectField, Object> row : rows) {
            Integer n = next();
            PW_Login_Challenge__c record = new PW_Login_Challenge__c(
                PW_Email_Digest__c = PW_Digest.sha256Hex('email-' + n),
                PW_Code_Digest__c = PW_Digest.sha256Hex('code-' + n),
                PW_Link_Digest__c = PW_Digest.sha256Hex('link-' + n + '-' + Crypto.getRandomLong()),
                PW_Expires_At__c = Datetime.now().addMinutes(15),
                PW_Attempts__c = 0,
                PW_Consumed__c = false
            );
            records.add((PW_Login_Challenge__c) apply(record, row));
        }
        Database.insert(records, AccessLevel.SYSTEM_MODE);
        return records;
    }

    /**
     * Inserts Rate Limit Buckets. Defaults: a random unique digest, a window starting now, count 0.
     * @param rows field values by field, one map per bucket
     * @return the inserted buckets
     */
    public static List<PW_Rate_Limit_Bucket__c> createRateLimitBuckets(List<Map<Schema.SObjectField, Object>> rows) {
        List<PW_Rate_Limit_Bucket__c> records = new List<PW_Rate_Limit_Bucket__c>();
        for (Map<Schema.SObjectField, Object> row : rows) {
            PW_Rate_Limit_Bucket__c record = new PW_Rate_Limit_Bucket__c(
                PW_Bucket_Digest__c = PW_Digest.sha256Hex('bucket-' + next() + '-' + Crypto.getRandomLong()),
                PW_Window_Start__c = Datetime.now(),
                PW_Count__c = 0
            );
            records.add((PW_Rate_Limit_Bucket__c) apply(record, row));
        }
        Database.insert(records, AccessLevel.SYSTEM_MODE);
        return records;
    }

    /**
     * Inserts the org-wide default Portwood Trigger Setting.
     * @param values field values by field
     * @return the inserted setting
     */
    public static PW_Trigger_Setting__c createTriggerSetting(Map<Schema.SObjectField, Object> values) {
        PW_Trigger_Setting__c setting = new PW_Trigger_Setting__c(SetupOwnerId = UserInfo.getOrganizationId());
        apply(setting, values);
        Database.insert(setting, AccessLevel.SYSTEM_MODE);
        return setting;
    }

    /**
     * Inserts an internal user with a profile and permission sets.
     * @param profileName profile name, for example `Standard User` or `Minimum Access - Salesforce`
     * @param permissionSetNames permission set API names to assign
     * @return the inserted user
     */
    public static User createUser(String profileName, List<String> permissionSetNames) {
        User person = newUser(profileName);
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Database.insert(person, AccessLevel.SYSTEM_MODE);
            List<PermissionSetAssignment> assignments = new List<PermissionSetAssignment>();
            for (PermissionSet permissionSet : [
                SELECT Id
                FROM PermissionSet
                WHERE Name IN :permissionSetNames
                WITH SYSTEM_MODE
            ]) {
                assignments.add(
                    new PermissionSetAssignment(AssigneeId = person.Id, PermissionSetId = permissionSet.Id)
                );
            }
            Database.insert(assignments, AccessLevel.SYSTEM_MODE);
        }
        return person;
    }

    private static User newUser(String profileName) {
        Integer n = next();
        String unique = 'pw' + n + '.' + Math.abs(Crypto.getRandomInteger()) + '@example.org';
        return new User(
            ProfileId = [SELECT Id FROM Profile WHERE Name = :profileName WITH SYSTEM_MODE LIMIT 1]
            .Id,
            Username = unique,
            Email = unique,
            LastName = 'Tester ' + n,
            Alias = ('pw' + n).left(8),
            TimeZoneSidKey = 'America/New_York',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US'
        );
    }

    private static Boolean needsContact(List<Map<Schema.SObjectField, Object>> rows, Schema.SObjectField field) {
        for (Map<Schema.SObjectField, Object> row : rows) {
            if (!row.containsKey(field)) {
                return true;
            }
        }
        return false;
    }

    private static SObject apply(SObject record, Map<Schema.SObjectField, Object> values) {
        if (values != null) {
            for (Schema.SObjectField field : values.keySet()) {
                record.put(field, values.get(field));
            }
        }
        return record;
    }

    private static Integer next() {
        sequence++;
        return sequence;
    }
}
