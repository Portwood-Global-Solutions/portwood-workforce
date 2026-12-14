/**
 * Tests for the Households part of the People service (People.assignHouseholds, A15), through the
 * registry, as its callers reach it. Volunteers are made with the Contact trigger bypassed, as if
 * loaded with triggers off, so each test calls the service itself. The org model is a double that
 * says NPSP is not installed, so the tests mean the same in every org; the Person Account path
 * runs for real in PW_PeopleHouseholdsSystemTest.
 */
@IsTest(testFor='ApexClass:PW_PeopleHouseholdsService')
private class PW_PeopleHouseholdsServiceTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    /** This org, but with no NPSP. */
    private class WithoutNpsp extends PW_PeopleHouseholdsSystem.OrgModel {
        public override Boolean npspGivesAccounts() {
            return false;
        }
    }

    /** An org whose NPSP gives every Contact an Account. */
    private class WithNpsp extends PW_PeopleHouseholdsSystem.OrgModel {
        public override Boolean npspGivesAccounts() {
            return true;
        }
    }

    private static void settings(Boolean makeHouseholds, String householdOwner) {
        PW_PeopleHouseholdsSystem.settingsOverride = new PW_Settings__mdt(
            PW_Make_Households__c = makeHouseholds,
            PW_Household_Owner__c = householdOwner
        );
    }

    private static User hanaOwner() {
        User owner = PW_TestDataFactory.user().withProfile('Standard User').insertOne();
        System.runAs(runner()) {
            SObject role = new PW_TestDataFactoryEngine(UserRole.SObjectType)
                .saveRows(
                    new List<Map<SObjectField, Object>>{
                        new Map<SObjectField, Object>{ UserRole.Name => 'Portwood Household Owners' }
                    }
                )[0];
            Database.update(new User(Id = owner.Id, UserRoleId = role.Id), AccessLevel.SYSTEM_MODE);
        }
        return owner;
    }

    private static List<Contact> loadedWithTriggersOff(List<Map<Schema.SObjectField, Object>> rows) {
        PW_TriggerHandler.bypass('Contact');
        List<Contact> people = PW_TestDataFactory.createContacts(rows);
        PW_TriggerHandler.clearBypass('Contact');
        return people;
    }

    private static List<Contact> volunteersLoadedWithTriggersOff(Integer count) {
        PW_TriggerHandler.bypass('Contact');
        List<Contact> people = PW_TestDataFactory.contact().withVolunteerStatus('Active').insertMany(count);
        PW_TriggerHandler.clearBypass('Contact');
        return people;
    }

    private static List<Id> idsOf(List<Contact> people) {
        return new List<Id>(new Map<Id, Contact>(people).keySet());
    }

    private static Map<Id, Contact> reread(List<Contact> people) {
        return new Map<Id, Contact>(
            [
                SELECT Id, AccountId, PW_Manages_Household__c, Account.Name, Account.OwnerId, Account.PW_Is_Household__c
                FROM Contact
                WHERE Id IN :people
                WITH SYSTEM_MODE
            ]
        );
    }

    private static Integer accountCount() {
        return [SELECT COUNT() FROM Account WITH SYSTEM_MODE LIMIT 10000];
    }

    @IsTest
    static void theRegistryHandsOutTheBuiltPart() {
        System.runAs(runner()) {
            Assert.isInstanceOfType(
                PW_PeopleServices.households(),
                PW_PeopleHouseholdsService.class,
                'Callers reach the built Households part, not its stub'
            );
        }
    }

    @IsTest
    static void aNewVolunteerGetsAHouseholdAccountOfTheirOwn() {
        User hana = hanaOwner();
        System.runAs(runner()) {
            PW_PeopleHouseholdsSystem.orgModel = new WithoutNpsp();
            settings(true, hana.Username);
            List<Contact> people = loadedWithTriggersOff(
                new List<Map<Schema.SObjectField, Object>>{
                    new Map<Schema.SObjectField, Object>{
                        Contact.FirstName => 'Noa',
                        Contact.LastName => 'Park',
                        Contact.Email => 'noa.park@example.org',
                        Contact.PW_Volunteer_Status__c => 'Applicant'
                    },
                    new Map<Schema.SObjectField, Object>{
                        Contact.FirstName => 'Ava',
                        Contact.LastName => 'Reed',
                        Contact.PW_Volunteer_Status__c => 'Active'
                    }
                }
            );
            Test.startTest();
            // Noa signs up on the portal, as the site guest; staff add Ava.
            PW_PeopleHouseholdsSystem.guestOverride = true;
            Integer given = PW_PeopleServices.households().assignHouseholds(new List<Id>{ people[0].Id });
            PW_PeopleHouseholdsSystem.guestOverride = false;
            given += PW_PeopleServices.households().assignHouseholds(new List<Id>{ people[1].Id });
            Test.stopTest();
            Assert.areEqual(2, given, 'Both volunteers are given an Account');
            Map<Id, Contact> after = reread(people);
            Contact noa = after.get(people[0].Id);
            Contact ava = after.get(people[1].Id);
            Assert.areEqual('Park Household', noa.Account.Name, 'The household is named from the last name');
            Assert.isTrue(noa.Account.PW_Is_Household__c, 'The Account is marked as a household');
            Assert.areEqual(hana.Id, noa.Account.OwnerId, 'The Household Owner owns it');
            Assert.isTrue(noa.PW_Manages_Household__c, 'The volunteer manages their household');
            Assert.areEqual('Reed Household', ava.Account.Name, 'Ava gets her own household');
            Assert.areNotEqual(noa.AccountId, ava.AccountId, 'Never one shared Account');
        }
    }

    @IsTest
    static void peopleWhoAreNotVolunteersOrAlreadyHaveAnAccountAreLeftAlone() {
        System.runAs(runner()) {
            PW_PeopleHouseholdsSystem.orgModel = new WithoutNpsp();
            settings(true, null);
            Account acme = PW_TestDataFactory.account().put('Name', 'Acme Logistics').insertOne();
            List<Contact> people = loadedWithTriggersOff(
                new List<Map<Schema.SObjectField, Object>>{
                    new Map<Schema.SObjectField, Object>{
                        Contact.FirstName => 'Dana',
                        Contact.LastName => 'Lee',
                        Contact.PW_Volunteer_Status__c => null
                    },
                    new Map<Schema.SObjectField, Object>{
                        Contact.FirstName => 'Cy',
                        Contact.LastName => 'Lane',
                        Contact.PW_Volunteer_Status__c => 'Active',
                        Contact.AccountId => acme.Id
                    }
                }
            );
            Integer accountsBefore = accountCount();
            Test.startTest();
            Integer given = PW_PeopleServices.households().assignHouseholds(idsOf(people));
            Test.stopTest();
            Assert.areEqual(0, given, 'No one is given an Account');
            Map<Id, Contact> after = reread(people);
            Assert.isNull(after.get(people[0].Id).AccountId, 'Dana is not a volunteer and still has no Account');
            Assert.areEqual(acme.Id, after.get(people[1].Id).AccountId, 'Cy stays in Acme Logistics');
            Assert.areEqual(accountsBefore, accountCount(), 'No Account is created');
        }
    }

    @IsTest
    static void twoHundredVolunteersGetTwoHundredHouseholdsWithinBudget() {
        System.runAs(runner()) {
            PW_PeopleHouseholdsSystem.orgModel = new WithoutNpsp();
            settings(true, null);
            List<Contact> people = volunteersLoadedWithTriggersOff(200);
            Test.startTest();
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            Integer given = PW_PeopleServices.households().assignHouseholds(idsOf(people));
            Integer usedQueries = Limits.getQueries() - queries;
            Integer usedStatements = Limits.getDmlStatements() - statements;
            Integer usedCpu = Limits.getCpuTime() - cpu;
            Test.stopTest();
            Assert.areEqual(200, given, 'All 200 are given an Account in one call');
            Assert.isTrue(usedQueries <= 4, 'Budget is 4 SOQL; used ' + usedQueries);
            Assert.isTrue(usedStatements <= 2, 'Budget is 2 DML; used ' + usedStatements);
            Assert.isTrue(usedCpu <= 2000, 'Budget is 2000 ms CPU; used ' + usedCpu);
            Set<Id> households = new Set<Id>();
            for (Contact person : reread(people).values()) {
                households.add(person.AccountId);
            }
            households.remove(null);
            Assert.areEqual(200, households.size(), 'Each of the 200 has an Account of their own');
        }
    }

    @IsTest
    static void makeHouseholdsOffMakesNoAccount() {
        System.runAs(runner()) {
            PW_PeopleHouseholdsSystem.orgModel = new WithoutNpsp();
            settings(false, null);
            List<Contact> people = volunteersLoadedWithTriggersOff(2);
            Integer accountsBefore = accountCount();
            Assert.areEqual(0, PW_PeopleServices.households().assignHouseholds(idsOf(people)), 'Answers 0');
            Assert.areEqual(accountsBefore, accountCount(), 'No Account is created');
        }
    }

    @IsTest
    static void npspHouseholdsMakeNoAccount() {
        System.runAs(runner()) {
            PW_PeopleHouseholdsSystem.orgModel = new WithNpsp();
            settings(true, null);
            List<Contact> people = volunteersLoadedWithTriggersOff(2);
            Integer accountsBefore = accountCount();
            Assert.areEqual(0, PW_PeopleServices.households().assignHouseholds(idsOf(people)), 'Answers 0');
            Assert.areEqual(accountsBefore, accountCount(), 'NPSP keeps its own model');
        }
    }

    @IsTest
    static void moreThanTwoHundredIsRefusedAndNoneIsNothing() {
        System.runAs(runner()) {
            List<Id> tooMany = new List<Id>();
            String prefix = Contact.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix();
            for (Integer i = 0; i < 201; i++) {
                tooMany.add(Id.valueOf(prefix + String.valueOf(i).leftPad(12, '0')));
            }
            try {
                PW_PeopleServices.households().assignHouseholds(tooMany);
                Assert.fail('More than 200 Contacts is refused');
            } catch (PW_Exception error) {
                Assert.areEqual('PW_Error_Too_Many', error.getLabelKey(), 'Refused with the too-many error');
            }
            Assert.areEqual(0, PW_PeopleServices.households().assignHouseholds(null), 'No Contacts answers 0');
            Assert.areEqual(
                0,
                PW_PeopleServices.households().assignHouseholds(new List<Id>{ null }),
                'A blank Id is ignored'
            );
        }
    }
}
