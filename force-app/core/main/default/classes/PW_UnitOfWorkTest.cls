/**
 * Tests for PW_UnitOfWork.
 */
@IsTest(testFor='ApexClass:PW_UnitOfWork')
private class PW_UnitOfWorkTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private static PW_UnitOfWork newUnit() {
        return new PW_UnitOfWork(new List<Schema.SObjectType>{ Account.SObjectType, Contact.SObjectType });
    }

    @IsTest
    static void insertsParentsThenTwoHundredChildren() {
        System.runAs(runner()) {
            PW_UnitOfWork unit = newUnit();
            Account parent = new Account(Name = 'Unit Parent');
            unit.registerNew(parent);
            for (Integer i = 0; i < 200; i++) {
                unit.registerNew(new Contact(LastName = 'Child ' + i), Contact.AccountId, parent);
            }
            Integer before = Limits.getDmlStatements();
            unit.commitWork();
            Integer statements = Limits.getDmlStatements() - before;
            Assert.isNotNull(parent.Id, 'The parent is saved');
            Assert.areEqual(
                200,
                [SELECT COUNT() FROM Contact WHERE AccountId = :parent.Id WITH USER_MODE],
                'Every child points at the new parent'
            );
            Assert.areEqual(3, statements, 'A savepoint and two insert levels take three statements');
        }
    }

    @IsTest
    static void updatesDeletesAndPublishes() {
        System.runAs(runner()) {
            List<Account> accounts = PW_TestDataFactory.createAccounts(200);
            List<Contact> contacts = PW_TestDataFactory.createContacts(2);
            PW_UnitOfWork unit = newUnit();
            for (Account record : accounts) {
                unit.registerDirty(new Account(Id = record.Id, Name = 'Renamed'));
            }
            unit.registerDirty(new Contact(Id = contacts[0].Id, LastName = 'Changed'));
            unit.registerDeleted(contacts[1]);
            unit.registerPublish(new PW_Error_Log_Event__e(PW_Source__c = 'UnitOfWorkTest', PW_Severity__c = 'INFO'));
            Test.startTest();
            Integer before = Limits.getDmlStatements();
            unit.commitWork();
            Integer statements = Limits.getDmlStatements() - before;
            Test.stopTest();
            Assert.areEqual(4, statements, 'A savepoint, one update, one delete, and one publish');
            Assert.areEqual(
                200,
                [SELECT COUNT() FROM Account WHERE Name = 'Renamed' WITH USER_MODE],
                'Every Account is updated'
            );
            Assert.areEqual(
                0,
                [SELECT COUNT() FROM Contact WHERE Id = :contacts[1].Id WITH USER_MODE],
                'The Contact is deleted'
            );
            Assert.areEqual(
                1,
                [SELECT COUNT() FROM PW_Error_Log__c WITH SYSTEM_MODE],
                'The event published and was logged'
            );
        }
    }

    @IsTest
    static void rollsBackEverythingOnFailure() {
        System.runAs(runner()) {
            PW_UnitOfWork unit = newUnit();
            Account parent = new Account(Name = 'Rolled Back');
            unit.registerNew(parent);
            unit.registerNew(new Contact(FirstName = 'No Last Name'), Contact.AccountId, parent);
            try {
                unit.commitWork();
                Assert.fail('A Contact with no last name must fail');
            } catch (DmlException error) {
                Assert.areEqual(
                    0,
                    [SELECT COUNT() FROM Account WHERE Name = 'Rolled Back' WITH USER_MODE],
                    'The Account rolled back'
                );
            }
        }
    }

    @IsTest
    static void refusesNestingDeeperThanThreeLevels() {
        System.runAs(runner()) {
            PW_UnitOfWork unit = new PW_UnitOfWork(new List<Schema.SObjectType>{ Account.SObjectType });
            Account parent = new Account(Name = 'Level 1');
            unit.registerNew(parent);
            for (Integer level = 2; level <= 4; level++) {
                Account child = new Account(Name = 'Level ' + level);
                unit.registerNew(child, Account.ParentId, parent);
                parent = child;
            }
            try {
                unit.commitWork();
                Assert.fail('Four levels must be refused');
            } catch (PW_Exception error) {
                Assert.isTrue(
                    error.getMessage().contains(String.valueOf(PW_UnitOfWork.MAX_INSERT_LEVELS)),
                    'The message names the limit'
                );
                Assert.areEqual(
                    0,
                    [SELECT COUNT() FROM Account WHERE Name LIKE 'Level %' WITH USER_MODE],
                    'Nothing is saved'
                );
            }
        }
    }

    @IsTest
    static void refusesBadRegistrations() {
        System.runAs(runner()) {
            Account saved = PW_TestDataFactory.createAccounts(1)[0];
            PW_UnitOfWork unit = newUnit();
            List<String> failures = new List<String>();
            try {
                unit.registerNew(saved);
            } catch (PW_Exception error) {
                failures.add('saved as new');
            }
            try {
                unit.registerDirty(new Account(Name = 'Unsaved'));
            } catch (PW_Exception error) {
                failures.add('unsaved as dirty');
            }
            try {
                unit.registerDeleted(null);
            } catch (PW_Exception error) {
                failures.add('null delete');
            }
            try {
                unit.registerNew(new Opportunity(Name = 'Unknown type'));
            } catch (PW_Exception error) {
                failures.add('unknown type');
            }
            try {
                unit.registerPublish(null);
            } catch (PW_Exception error) {
                failures.add('null event');
            }
            try {
                unit.registerRelationship(new Contact(), null, saved);
            } catch (PW_Exception error) {
                failures.add('no field');
            }
            try {
                new PW_UnitOfWork(new List<Schema.SObjectType>());
            } catch (PW_Exception error) {
                failures.add('no order');
            }
            Assert.areEqual(7, failures.size(), 'Every bad registration is refused: ' + failures);
        }
    }

    @IsTest
    static void emptyUnitDoesNothing() {
        System.runAs(runner()) {
            Integer before = Limits.getDmlStatements();
            newUnit().commitWork();
            Assert.areEqual(1, Limits.getDmlStatements() - before, 'An empty unit only sets its savepoint');
        }
    }
}
