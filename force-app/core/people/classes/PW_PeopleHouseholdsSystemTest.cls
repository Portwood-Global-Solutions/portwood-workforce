/**
 * Tests for PW_PeopleHouseholdsSystem and PW_PeopleHouseholdsSelector: the Household Owner rules,
 * the site guest, Person Accounts and NPSP found through describe, and what happens when a
 * household cannot be saved. The Person Account test runs this org's real model: in an org with
 * Person Accounts (pwv-preview, and scratch orgs from project-scratch-def.json) it checks the
 * business record type and leaves a person account alone; without them it checks the default.
 */
@IsTest(testFor='ApexClass:PW_PeopleHouseholdsSystem, ApexClass:PW_PeopleHouseholdsSelector')
private class PW_PeopleHouseholdsSystemTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    /** This org's model, with NPSP left out, so the tests mean the same with NPSP installed. */
    private class NoNpsp extends PW_PeopleHouseholdsSystem.OrgModel {
        public override Boolean npspGivesAccounts() {
            return false;
        }
    }

    private static void useOwner(String username) {
        PW_PeopleHouseholdsSystem.orgModel = new NoNpsp();
        PW_PeopleHouseholdsSystem.settingsOverride = new PW_Settings__mdt(
            PW_Make_Households__c = true,
            PW_Household_Owner__c = username
        );
    }

    // Saves a role in its own runAs block, as setup records must be, and gives it to the user.
    private static void giveRole(User someone) {
        System.runAs(runner()) {
            Id roleId = new PW_TestDataFactoryEngine(UserRole.SObjectType)
                    .saveRows(
                        new List<Map<SObjectField, Object>>{
                            new Map<SObjectField, Object>{ UserRole.Name => 'Household Owner Test Role' }
                        }
                    )[0]
                .Id;
            Database.update(new User(Id = someone.Id, UserRoleId = roleId), AccessLevel.SYSTEM_MODE);
        }
    }

    private static void deactivate(User someone) {
        System.runAs(runner()) {
            Database.update(new User(Id = someone.Id, IsActive = false), AccessLevel.SYSTEM_MODE);
        }
    }

    private static Set<Id> volunteers(Integer count) {
        PW_TriggerHandler.bypass('Contact');
        List<Contact> made = PW_TestDataFactory.contact().withVolunteerStatus('Active').insertMany(count);
        PW_TriggerHandler.clearBypass('Contact');
        // A copy: a map's key set cannot be added to.
        return new Set<Id>(new Map<Id, Contact>(made).keySet());
    }

    private static List<Contact> withAccounts(Set<Id> contactIds) {
        return [SELECT Id, LastName, AccountId, Account.OwnerId FROM Contact WHERE Id IN :contactIds WITH SYSTEM_MODE];
    }

    private static List<PW_Error_Log__c> logs() {
        return [
            SELECT PW_Message__c, PW_Severity__c, PW_Context_Id__c
            FROM PW_Error_Log__c
            WHERE PW_Source__c = :PW_PeopleHouseholdsSystem.SOURCE
            WITH SYSTEM_MODE
            ORDER BY CreatedDate, Id
        ];
    }

    private static Boolean npspInstalled() {
        try {
            Schema.describeSObjects(
                new List<String>{ 'npe01__Contacts_And_Orgs_Settings__c' },
                SObjectDescribeOptions.DEFERRED
            );
            return true;
        } catch (InvalidParameterValueException notInstalled) {
            return false;
        }
    }

    @IsTest
    static void anInactiveOwnerAnOwnerWithNoRoleOrAnUnknownOneMakesNoAccountAndLogs() {
        User noRole = PW_TestDataFactory.user().withProfile('Standard User').insertOne();
        User gone = PW_TestDataFactory.user().withProfile('Standard User').insertOne();
        giveRole(gone);
        deactivate(gone);
        System.runAs(runner()) {
            Set<Id> people = volunteers(3);
            Test.startTest();
            useOwner(noRole.Username);
            Integer withoutRole = PW_PeopleHouseholdsSystem.assign(people);
            useOwner(gone.Username);
            Integer inactive = PW_PeopleHouseholdsSystem.assign(people);
            useOwner('nobody.' + UserInfo.getOrganizationId() + '@example.org');
            Integer unknown = PW_PeopleHouseholdsSystem.assign(people);
            Test.stopTest();
            Assert.areEqual(0, withoutRole + inactive + unknown, 'No Account is made for any of them');
            for (Contact person : withAccounts(people)) {
                Assert.isNull(person.AccountId, 'The volunteer is left for the nightly job');
            }
            List<PW_Error_Log__c> written = logs();
            Assert.areEqual(3, written.size(), 'Each refusal is logged');
            for (PW_Error_Log__c log : written) {
                Assert.isTrue(log.PW_Message__c.startsWith('PW_Error_Validation'), 'Logged as a validation error');
                Assert.isTrue(log.PW_Message__c.contains('PW_Household_Owner__c'), 'The log names the setting');
            }
        }
    }

    @IsTest
    static void theHouseholdOwnerOwnsTheHouseholdsAndIsReadOncePerTransaction() {
        User owner = PW_TestDataFactory.user().withProfile('Standard User').insertOne();
        giveRole(owner);
        System.runAs(runner()) {
            useOwner('  ' + owner.Username + ' ');
            Set<Id> first = volunteers(2);
            Set<Id> second = volunteers(2);
            Test.startTest();
            Integer queries = Limits.getQueries();
            Integer given = PW_PeopleHouseholdsSystem.assign(first);
            Integer firstQueries = Limits.getQueries() - queries;
            given += PW_PeopleHouseholdsSystem.assign(second);
            Integer secondQueries = Limits.getQueries() - queries - firstQueries;
            Test.stopTest();
            Assert.areEqual(4, given, 'All four are given a household');
            Assert.isTrue(secondQueries < firstQueries, 'The owner is looked up once per transaction');
            first.addAll(second);
            for (Contact person : withAccounts(first)) {
                Assert.areEqual(owner.Id, person.Account.OwnerId, 'The Household Owner owns the household');
            }
        }
    }

    @IsTest
    static void aBlankOwnerMeansTheRunningUserButNeverTheSiteGuest() {
        System.runAs(runner()) {
            useOwner(null);
            Set<Id> staffAdded = volunteers(1);
            Set<Id> signedUp = volunteers(1);
            Test.startTest();
            Integer byStaff = PW_PeopleHouseholdsSystem.assign(staffAdded);
            PW_PeopleHouseholdsSystem.guestOverride = true;
            Integer byGuest = PW_PeopleHouseholdsSystem.assign(signedUp);
            Test.stopTest();
            Assert.areEqual(1, byStaff, 'Staff who add a volunteer own the household');
            Assert.areEqual(UserInfo.getUserId(), withAccounts(staffAdded)[0].Account.OwnerId, 'Owned by them');
            Assert.areEqual(0, byGuest, 'The site guest cannot own the household');
            Assert.isNull(withAccounts(signedUp)[0].AccountId, 'Left for the nightly job');
            List<PW_Error_Log__c> written = logs();
            Assert.areEqual(1, written.size(), 'The guest case is logged');
            Assert.isTrue(written[0].PW_Message__c.contains('PW_Household_Owner__c'), 'The log names the setting');
        }
    }

    private static Boolean hasPersonAccounts() {
        return Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED)
            .fields.getMap()
            .containsKey('ispersonaccount');
    }

    private static List<SObject> readAsText(String soql, Map<String, Object> binds) {
        return Database.queryWithBinds(soql, binds, AccessLevel.SYSTEM_MODE);
    }

    // Pat Gray, a volunteer who is a person account. Person Account fields are set by name, because
    // they exist only in orgs with Person Accounts.
    private static Id patGrayPersonContact() {
        Id personType = readAsText(
                'SELECT Id FROM RecordType WHERE SobjectType = :objectName AND IsPersonType = TRUE AND IsActive = TRUE LIMIT 1',
                new Map<String, Object>{ 'objectName' => 'Account' }
            )[0]
            .Id;
        // A person account takes no Name, so it is made by the bare engine, without the Account
        // builder's default Name.
        Map<String, Schema.SObjectField> fields = Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED)
            .fields.getMap();
        SObject pat = new PW_TestDataFactoryEngine(Account.SObjectType)
            .saveRows(
                new List<Map<Schema.SObjectField, Object>>{
                    new Map<Schema.SObjectField, Object>{
                        fields.get('recordtypeid') => personType,
                        fields.get('firstname') => 'Pat',
                        fields.get('lastname') => 'Gray',
                        fields.get('pw_volunteer_status__pc') => 'Active'
                    }
                }
            )[0];
        return (Id) readAsText(
                'SELECT PersonContactId FROM Account WHERE Id = :accountId',
                new Map<String, Object>{ 'accountId' => pat.Id }
            )[0]
            .get('PersonContactId');
    }

    @IsTest
    static void inAPersonAccountOrgPlainVolunteersGetABusinessHousehold() {
        System.runAs(runner()) {
            useOwner(null);
            PW_PeopleHouseholdsSystem.OrgModel real = new PW_PeopleHouseholdsSystem.OrgModel();
            Assert.areEqual(hasPersonAccounts(), real.hasPersonAccounts(), 'Person Accounts are found by describe');
            PW_TriggerHandler.bypass('Contact');
            Set<Id> noa = new Map<Id, Contact>(
                    PW_TestDataFactory.createContacts(
                        new List<Map<Schema.SObjectField, Object>>{
                            new Map<Schema.SObjectField, Object>{
                                Contact.FirstName => 'Noa',
                                Contact.LastName => 'Park',
                                Contact.PW_Volunteer_Status__c => 'Active'
                            }
                        }
                    )
                )
                .keySet();
            PW_TriggerHandler.clearBypass('Contact');
            Set<Id> both = new Set<Id>(noa);
            if (hasPersonAccounts()) {
                both.add(patGrayPersonContact());
            }
            Integer accountsBefore = [SELECT COUNT() FROM Account WITH SYSTEM_MODE LIMIT 10000];
            Test.startTest();
            Integer given = PW_PeopleHouseholdsSystem.assign(both);
            Test.stopTest();
            Assert.areEqual(1, given, 'Only Noa is given an Account');
            Assert.areEqual(
                accountsBefore + 1,
                [SELECT COUNT() FROM Account WITH SYSTEM_MODE LIMIT 10000],
                'No other Account is made'
            );
            Id household = withAccounts(noa)[0].AccountId;
            if (!hasPersonAccounts()) {
                Assert.isNull(real.householdRecordTypeId(), 'Without Person Accounts the default record type is kept');
                try {
                    new PW_PeopleHouseholdsSelector(AccessLevel.SYSTEM_MODE).businessAccountRecordTypes();
                    Assert.fail('Record types are read by person type only where Person Accounts are on');
                } catch (QueryException notHere) {
                    Assert.isNotNull(notHere.getMessage(), 'IsPersonType exists only with Person Accounts');
                }
                return;
            }
            Set<Id> business = new Map<Id, SObject>(
                    new PW_PeopleHouseholdsSelector(AccessLevel.SYSTEM_MODE).businessAccountRecordTypes()
                )
                .keySet();
            SObject saved = readAsText(
                'SELECT Name, RecordTypeId, IsPersonAccount, PW_Is_Household__c FROM Account WHERE Id = :household',
                new Map<String, Object>{ 'household' => household }
            )[0];
            Assert.areEqual('Park Household', saved.get('Name'), 'Noa gets Park Household');
            Assert.isTrue((Boolean) saved.get('PW_Is_Household__c'), 'Marked as a household');
            Assert.isFalse((Boolean) saved.get('IsPersonAccount'), 'A household is never a person account');
            Assert.isTrue(business.contains((Id) saved.get('RecordTypeId')), 'It has a business record type');
            Assert.areEqual(real.householdRecordTypeId(), saved.get('RecordTypeId'), 'Set explicitly');
            List<SObject> pat = readAsText(
                'SELECT Id FROM Account WHERE IsPersonAccount = TRUE AND LastName = :lastName AND PW_Is_Household__c = FALSE',
                new Map<String, Object>{ 'lastName' => 'Gray' }
            );
            Assert.areEqual(1, pat.size(), 'Pat\'s person account is unchanged');
        }
    }

    @IsTest
    static void npspIsFoundThroughDescribeAndAQueryWrittenAsText() {
        System.runAs(runner()) {
            PW_PeopleHouseholdsSystem.OrgModel real = new PW_PeopleHouseholdsSystem.OrgModel();
            Integer queries = Limits.getQueries();
            Boolean npsp = real.npspGivesAccounts();
            Assert.areEqual(npsp, real.npspGivesAccounts(), 'The answer is kept for the transaction');
            if (npspInstalled()) {
                Assert.isTrue(Limits.getQueries() - queries <= 1, 'NPSP settings are read once');
                return;
            }
            Assert.isFalse(npsp, 'Without NPSP, Portwood makes the households');
            Assert.areEqual(queries, Limits.getQueries(), 'Without NPSP its settings are never queried');
            try {
                new PW_PeopleHouseholdsSelector(AccessLevel.SYSTEM_MODE).npspAccountModel();
                Assert.fail('NPSP settings are read only after describe finds them');
            } catch (QueryException notInstalled) {
                Assert.isNotNull(notInstalled.getMessage(), 'The object does not exist here');
            }
        }
    }

    @IsTest
    static void theRecordTypeIsTheOnlyBusinessOneElseTheUsersDefaultElseTheFirst() {
        String prefix = '012';
        Id first = Id.valueOf(prefix + '000000000001');
        Id second = Id.valueOf(prefix + '000000000002');
        System.runAs(runner()) {
            Assert.isNull(PW_PeopleHouseholdsSystem.chooseRecordType(new List<Id>(), new Set<Id>()), 'None: default');
            Assert.areEqual(
                second,
                PW_PeopleHouseholdsSystem.chooseRecordType(new List<Id>{ second }, new Set<Id>{ first }),
                'The only business record type'
            );
            Assert.areEqual(
                second,
                PW_PeopleHouseholdsSystem.chooseRecordType(new List<Id>{ first, second }, new Set<Id>{ second }),
                'The running user\'s default, when it is a business one'
            );
            Assert.areEqual(
                first,
                PW_PeopleHouseholdsSystem.chooseRecordType(new List<Id>{ first, second }, new Set<Id>()),
                'Else the first by API name'
            );
        }
    }

    @IsTest
    static void aHouseholdThatCannotBeSavedIsLoggedAndTheVolunteerLeftForTheNightlyJob() {
        User gone = PW_TestDataFactory.user().withProfile('Standard User').insertOne();
        deactivate(gone);
        System.runAs(runner()) {
            PW_PeopleHouseholdsSystem.orgModel = new NoNpsp();
            Set<Id> people = volunteers(2);
            Test.startTest();
            Integer given = PW_PeopleHouseholdsSystem.giveHouseholds(withAccounts(people), gone.Id);
            Test.stopTest();
            Assert.areEqual(0, given, 'An inactive owner cannot own the households');
            for (Contact person : withAccounts(people)) {
                Assert.isNull(person.AccountId, 'The volunteer still has no Account');
            }
            List<PW_Error_Log__c> written = logs();
            Assert.areEqual(2, written.size(), 'Each household that was not saved is logged');
            Assert.isTrue(people.contains(Id.valueOf(written[0].PW_Context_Id__c)), 'The log names the Contact');
        }
    }

    @IsTest
    static void aContactThatCannotBeMovedHasItsNewAccountRemoved() {
        System.runAs(runner()) {
            Id contactId = new List<Id>(volunteers(1))[0];
            Account household = PW_TestDataFactory.account().put('Name', 'Gone Household').insertOne();
            Database.delete(new Contact(Id = contactId), true, AccessLevel.SYSTEM_MODE);
            List<PW_ErrorLog.Entry> problems = new List<PW_ErrorLog.Entry>();
            Integer moved = PW_PeopleHouseholdsSystem.moveIntoHouseholds(
                new List<Contact>{ new Contact(Id = contactId, AccountId = household.Id) },
                problems
            );
            Assert.areEqual(0, moved, 'A deleted Contact cannot be moved');
            Assert.areEqual(1, problems.size(), 'The problem is kept for the log');
            Assert.areEqual(String.valueOf(contactId), problems[0].contextId, 'It names the Contact');
            Assert.areEqual(
                0,
                [SELECT COUNT() FROM Account WHERE Id = :household.Id WITH SYSTEM_MODE],
                'No empty household is left behind'
            );
        }
    }
}
