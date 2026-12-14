/**
 * Tests for PW_ContactTriggerHandler and the sign-in clean-up in PW_IdentitySystem: deleting,
 * merging, or changing the email address of a Contact ends its portal sign-ins. And households
 * (A15): a volunteer with no Account gets a household of their own after insert, and when a
 * Volunteer Status is set or the Account is cleared.
 */
@IsTest(testFor='ApexClass:PW_ContactTriggerHandler, ApexTrigger:PW_ContactTrigger, ApexClass:PW_IdentitySystem')
private class PW_ContactTriggerHandlerTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    /**
     * Gives each Contact one session and one open challenge.
     * @param contacts the Contacts
     */
    private static void signInsFor(List<Contact> contacts) {
        List<Map<Schema.SObjectField, Object>> sessions = new List<Map<Schema.SObjectField, Object>>();
        List<Map<Schema.SObjectField, Object>> challenges = new List<Map<Schema.SObjectField, Object>>();
        for (Contact person : contacts) {
            sessions.add(new Map<Schema.SObjectField, Object>{ PW_Portal_Session__c.PW_Contact__c => person.Id });
            challenges.add(new Map<Schema.SObjectField, Object>{ PW_Login_Challenge__c.PW_Contact__c => person.Id });
        }
        PW_TestDataFactory.createPortalSessions(sessions);
        PW_TestDataFactory.createLoginChallenges(challenges);
    }

    /** This org's model with NPSP left out, so the household tests mean the same everywhere. */
    private class HouseholdsHere extends PW_PeopleHouseholdsSystem.OrgModel {
        public override Boolean npspGivesAccounts() {
            return false;
        }
    }

    private static void makeHouseholds() {
        PW_PeopleHouseholdsSystem.orgModel = new HouseholdsHere();
        PW_PeopleHouseholdsSystem.settingsOverride = new PW_Settings__mdt(PW_Make_Households__c = true);
    }

    private static Map<Id, Contact> accountsOf(List<Contact> contacts) {
        return new Map<Id, Contact>(
            [SELECT Id, AccountId, Account.Name FROM Contact WHERE Id IN :contacts WITH SYSTEM_MODE]
        );
    }

    private static Integer liveSessions() {
        return [SELECT COUNT() FROM PW_Portal_Session__c WHERE PW_Revoked__c = FALSE WITH SYSTEM_MODE];
    }

    private static Integer openChallenges() {
        return [SELECT COUNT() FROM PW_Login_Challenge__c WHERE PW_Consumed__c = FALSE WITH SYSTEM_MODE];
    }

    @IsTest
    static void aRealEmailChangeEndsSignInsForTwoHundredContacts() {
        System.runAs(runner()) {
            List<Contact> contacts = PW_TestDataFactory.createContacts(200);
            signInsFor(contacts);
            List<Contact> changes = new List<Contact>();
            for (Integer i = 0; i < 200; i++) {
                String email = contacts[i].Email;
                changes.add(
                    new Contact(
                        Id = contacts[i].Id,
                        Email = Math.mod(i, 2) == 0 ? 'moved' + i + '@example.org' : ' ' + email.toUpperCase()
                    )
                );
            }
            Test.startTest();
            update as system changes;
            Test.stopTest();
            Assert.areEqual(100, liveSessions(), 'Sessions end only where the address really changed');
            Assert.areEqual(100, openChallenges(), 'Open challenges close only where the address really changed');
        }
    }

    @IsTest
    static void deletingTwoHundredContactsEndsTheirSignIns() {
        System.runAs(runner()) {
            List<Contact> contacts = PW_TestDataFactory.createContacts(200);
            signInsFor(contacts);
            Test.startTest();
            delete as system contacts;
            Test.stopTest();
            Assert.areEqual(0, liveSessions(), 'Every session is revoked');
            Assert.areEqual(0, openChallenges(), 'Every challenge is closed');
        }
    }

    @IsTest
    static void mergingEndsTheMergedContactsSignInsOnly() {
        System.runAs(runner()) {
            List<Contact> pair = PW_TestDataFactory.createContacts(2);
            signInsFor(pair);
            Test.startTest();
            Database.merge(new Contact(Id = pair[0].Id), pair[1].Id);
            Test.stopTest();
            List<PW_Portal_Session__c> sessions = [
                SELECT PW_Contact__c, PW_Revoked__c, PW_Issued_Contact_Id__c
                FROM PW_Portal_Session__c
                WITH SYSTEM_MODE
                ORDER BY PW_Revoked__c
            ];
            Assert.areEqual(2, sessions.size(), 'Both sessions now point at the survivor');
            Assert.isFalse(sessions[0].PW_Revoked__c, 'The survivor keeps its own session');
            Assert.isTrue(sessions[1].PW_Revoked__c, 'The merged Contact\'s session is revoked');
            Assert.areEqual(pair[0].Id, sessions[1].PW_Contact__c, 'Merge moved it to the survivor');
            Assert.areEqual(
                String.valueOf(pair[1].Id),
                sessions[1].PW_Issued_Contact_Id__c,
                'Still bound to the original'
            );
        }
    }

    @IsTest
    static void otherChangesKeepSignIns() {
        System.runAs(runner()) {
            List<Contact> contacts = PW_TestDataFactory.createContacts(1);
            signInsFor(contacts);
            update as system new Contact(Id = contacts[0].Id, Title = 'Lead');
            Assert.areEqual(1, liveSessions(), 'A change to another field keeps the session');
            Assert.areEqual(1, openChallenges(), 'And the open challenge');
        }
    }

    @IsTest
    static void insertingTwoHundredVolunteersGivesEachAHouseholdWithinBudget() {
        System.runAs(runner()) {
            makeHouseholds();
            Test.startTest();
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            List<Contact> contacts = PW_TestDataFactory.contact().withVolunteerStatus('Active').insertMany(200);
            Integer usedQueries = Limits.getQueries() - queries;
            Integer usedStatements = Limits.getDmlStatements() - statements;
            Test.stopTest();
            Set<Id> households = new Set<Id>();
            for (Contact person : accountsOf(contacts).values()) {
                Assert.isTrue(person.Account.Name.endsWith(' Household'), 'Each volunteer gets a household');
                households.add(person.AccountId);
            }
            Assert.areEqual(200, households.size(), 'Never one shared Account');
            Assert.isTrue(usedQueries <= 4, 'The trigger stays within 4 SOQL; used ' + usedQueries);
            Assert.isTrue(usedStatements <= 3, 'The insert and the trigger\'s 2 DML; used ' + usedStatements);
        }
    }

    @IsTest
    static void settingAVolunteerStatusGivesAHousehold() {
        System.runAs(runner()) {
            makeHouseholds();
            List<Contact> contacts = PW_TestDataFactory.createContacts(
                new List<Map<Schema.SObjectField, Object>>{
                    new Map<Schema.SObjectField, Object>{
                        Contact.LastName => 'Lee',
                        Contact.PW_Volunteer_Status__c => null
                    }
                }
            );
            Assert.isNull(accountsOf(contacts).get(contacts[0].Id).AccountId, 'Not a volunteer yet: no Account');
            Test.startTest();
            update as system new Contact(Id = contacts[0].Id, PW_Volunteer_Status__c = 'Applicant');
            Test.stopTest();
            Assert.areEqual(
                'Lee Household',
                accountsOf(contacts).get(contacts[0].Id).Account.Name,
                'Becoming a volunteer gives a household'
            );
        }
    }

    @IsTest
    static void clearingTheAccountGivesANewHouseholdButOtherChangesDoNot() {
        System.runAs(runner()) {
            makeHouseholds();
            List<Contact> contacts = PW_TestDataFactory.contact().withVolunteerStatus('Active').insertMany(1);
            PW_TriggerHandler.bypass('Contact');
            List<Contact> loaded = PW_TestDataFactory.contact().withVolunteerStatus('Active').insertMany(1);
            PW_TriggerHandler.clearBypass('Contact');
            Id firstHousehold = accountsOf(contacts).get(contacts[0].Id).AccountId;
            Test.startTest();
            update as system new List<Contact>{
                new Contact(Id = contacts[0].Id, AccountId = null),
                new Contact(Id = loaded[0].Id, Title = 'Driver')
            };
            Test.stopTest();
            Id secondHousehold = accountsOf(contacts).get(contacts[0].Id).AccountId;
            Assert.isNotNull(secondHousehold, 'A volunteer whose Account is cleared gets a household again');
            Assert.areNotEqual(firstHousehold, secondHousehold, 'A new one of their own');
            Assert.isNull(
                accountsOf(loaded).get(loaded[0].Id).AccountId,
                'Another change leaves a volunteer loaded without one for the nightly job'
            );
        }
    }
}
