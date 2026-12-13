/**
 * Tests for PW_HouseholdJob, the nightly backfill: every volunteer still without an Account gets a
 * household of their own, 200 to a batch within the assignHouseholds budget; the job is in the
 * catalog; it does not start when households are off; and an unexpected error is logged.
 */
@IsTest(testFor='ApexClass:PW_HouseholdJob')
private class PW_HouseholdJobTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    /** This org's model, with NPSP left out. */
    private class NoNpspHere extends PW_PeopleHouseholdsSystem.OrgModel {
        public override Boolean npspGivesAccounts() {
            return false;
        }
    }

    /** A Households part that always fails, to check the job logs it. */
    private class BrokenHouseholds implements PW_IPeopleHouseholdsService {
        /**
         * Always fails.
         * @param contactIds ignored
         * @return never returns
         */
        public Integer assignHouseholds(List<Id> contactIds) {
            throw new PW_Exception('Households are broken');
        }
    }

    private static void householdsOn(Boolean makeHouseholds) {
        PW_PeopleHouseholdsSystem.orgModel = new NoNpspHere();
        PW_PeopleHouseholdsSystem.settingsOverride = new PW_Settings__mdt(PW_Make_Households__c = makeHouseholds);
    }

    // As if loaded with triggers off: no household yet.
    private static List<Contact> loadedVolunteers(Integer count) {
        PW_TriggerHandler.bypass('Contact');
        List<Contact> loaded = PW_TestDataFactory.contact().withVolunteerStatus('Active').insertMany(count);
        PW_TriggerHandler.clearBypass('Contact');
        return loaded;
    }

    private static Integer batchesQueued() {
        return [
            SELECT COUNT()
            FROM AsyncApexJob
            WHERE JobType = 'BatchApex' AND ApexClass.Name = 'PW_HouseholdJob'
            WITH SYSTEM_MODE
        ];
    }

    @IsTest
    static void theNightlyJobGivesTwoHundredVolunteersWithoutAnAccountAHousehold() {
        System.runAs(runner()) {
            householdsOn(true);
            List<Contact> loaded = loadedVolunteers(200);
            Test.startTest();
            Database.executeBatch(new PW_HouseholdJob(), PW_HouseholdJob.BATCH_SIZE);
            Test.stopTest();
            Set<Id> households = new Set<Id>();
            for (Contact person : [SELECT AccountId, Account.Name FROM Contact WHERE Id IN :loaded WITH SYSTEM_MODE]) {
                Assert.isTrue(person.Account?.Name?.endsWith(' Household') == true, 'Each has a household');
                households.add(person.AccountId);
            }
            Assert.areEqual(200, households.size(), 'Each of the 200 has a household of their own');
            List<PW_Error_Log__c> notes = [
                SELECT PW_Message__c, PW_Severity__c
                FROM PW_Error_Log__c
                WHERE PW_Source__c = 'PW_HouseholdJob'
                WITH SYSTEM_MODE
            ];
            Assert.areEqual(1, notes.size(), 'The job notes what it did');
            Assert.areEqual(PW_ErrorLog.SEVERITY_INFO, notes[0].PW_Severity__c, 'As information, not an error');
            Assert.isTrue(notes[0].PW_Message__c.contains('200'), 'With the count');
        }
    }

    @IsTest
    static void eachBatchStaysWithinTheBudget() {
        System.runAs(runner()) {
            householdsOn(true);
            List<Contact> loaded = loadedVolunteers(200);
            PW_HouseholdJob job = new PW_HouseholdJob();
            Test.startTest();
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            job.execute((Database.BatchableContext) null, loaded);
            Integer usedQueries = Limits.getQueries() - queries;
            Integer usedStatements = Limits.getDmlStatements() - statements;
            Integer usedCpu = Limits.getCpuTime() - cpu;
            Test.stopTest();
            Assert.areEqual(200, job.given, 'One batch gives all 200 a household');
            Assert.isTrue(usedQueries <= 4, 'Budget is 4 SOQL; used ' + usedQueries);
            Assert.isTrue(usedStatements <= 2, 'Budget is 2 DML; used ' + usedStatements);
            Assert.isTrue(usedCpu <= 2000, 'Budget is 2000 ms CPU; used ' + usedCpu);
        }
    }

    @IsTest
    static void theScheduleStartsTheBatchOnlyWhenHouseholdsAreMade() {
        System.runAs(runner()) {
            householdsOn(false);
            Test.startTest();
            new PW_HouseholdJob().execute((SchedulableContext) null);
            Integer whileOff = batchesQueued();
            householdsOn(true);
            new PW_HouseholdJob().execute((SchedulableContext) null);
            Integer whileOn = batchesQueued();
            Test.stopTest();
            Assert.areEqual(0, whileOff, 'Nothing starts while Make Households is off');
            Assert.areEqual(1, whileOn, 'The batch starts when households are made');
        }
    }

    @IsTest
    static void theJobIsInTheCatalogAtHalfPastOne() {
        System.runAs(runner()) {
            PW_JobCatalog.Entry found;
            for (PW_JobCatalog.Entry entry : PW_JobCatalog.entries()) {
                if (entry.className == 'PW_HouseholdJob') {
                    found = entry;
                }
            }
            Assert.isNotNull(found, 'PW_HouseholdJob is a catalog job');
            Assert.areEqual('0 30 1 * * ?', found.cronExpression, 'It runs nightly at 01:30');
        }
    }

    @IsTest
    static void anUnexpectedErrorIsLoggedAndTheBatchFails() {
        System.runAs(runner()) {
            List<Contact> loaded = loadedVolunteers(1);
            PW_ServiceRegistry.setOverride('PW_PeopleHouseholdsService', new BrokenHouseholds());
            Test.startTest();
            try {
                new PW_HouseholdJob().execute((Database.BatchableContext) null, loaded);
                Assert.fail('The batch fails, so the next night tries again');
            } catch (PW_Exception error) {
                Assert.areEqual('Households are broken', error.getMessage(), 'The error is rethrown');
            }
            Test.stopTest();
            List<PW_Error_Log__c> logs = [
                SELECT PW_Message__c
                FROM PW_Error_Log__c
                WHERE PW_Source__c = 'PW_HouseholdJob'
                WITH SYSTEM_MODE
            ];
            Assert.areEqual(1, logs.size(), 'The error is logged');
            Assert.areEqual('Households are broken', logs[0].PW_Message__c, 'With its message');
        }
    }
}
