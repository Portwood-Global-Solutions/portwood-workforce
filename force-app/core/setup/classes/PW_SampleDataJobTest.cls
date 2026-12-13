/**
 * Tests for PW_SampleDataJob (card SET-008): each run inserts one step, parents before children,
 * and queues the next until the plan is done; a failed step stops the chain and is logged.
 */
@IsTest(testFor='ApexClass:PW_SampleDataJob')
private class PW_SampleDataJobTest {
    private static User admin() {
        return PW_TestDataFactory.user().withPermissionSetGroup('PW_Admin').insertOne();
    }

    // Three accounts, then contacts that point at them; lastName is the Contact LastName rule.
    private static void usePlan(Integer contacts, String lastName) {
        String accounts =
            '{"apiName":"Account","count":3,"dependsOn":[],"name":{"type":"Standard"},"fields":[' +
            '{"apiName":"Name","type":"Text","rule":{"kind":"pattern","pattern":"Sample Org {n}"}},' +
            '{"apiName":"PW_Seed_Ref__c","type":"Text","rule":{"kind":"sampleKey"}}]}';
        String people =
            '{"apiName":"Contact","count":' +
            contacts +
            ',"dependsOn":["Account"],"name":{"type":"Standard"},"fields":[' +
            '{"apiName":"LastName","type":"Text","rule":' +
            lastName +
            '},' +
            '{"apiName":"AccountId","type":"Lookup","referenceTo":"Account","rule":{"kind":"parent","strategy":"spread"}},' +
            '{"apiName":"PW_Seed_Ref__c","type":"Text","rule":{"kind":"sampleKey"}}]}';
        String plan = '{"version":1,"words":{},"objects":[' + people + ',' + accounts + ']}';
        PW_SampleDataPlanReader.cached = PW_SampleDataPlanReader.parse(plan);
    }

    private static List<Contact> sampleContacts() {
        return [
            SELECT Id, AccountId, PW_Seed_Ref__c
            FROM Contact
            WHERE PW_Seed_Ref__c LIKE 'sd-%'
            WITH SYSTEM_MODE
            ORDER BY PW_Seed_Ref__c
        ];
    }

    private static Map<Id, Account> sampleAccounts() {
        return new Map<Id, Account>([SELECT Id FROM Account WHERE PW_Seed_Ref__c LIKE 'sd-%' WITH SYSTEM_MODE]);
    }

    @IsTest
    static void loadsThePlanInStepsParentsFirst() {
        System.runAs(admin()) {
            usePlan(205, '{"kind":"const","value":"Sample"}');
            Test.startTest();
            System.enqueueJob(new PW_SampleDataJob('42', null));
            Test.stopTest();
            PW_SampleDataJob next = PW_SampleDataJob.queuedInTest;
            Integer accountsAfterFirstRun = sampleAccounts().size();
            Integer contactsAfterFirstRun = sampleContacts().size();

            Integer statementsBefore = Limits.getDmlStatements();
            Integer cpuBefore = Limits.getCpuTime();
            Boolean moreAfterSecond = next.runStep();
            Integer statements = Limits.getDmlStatements() - statementsBefore;
            Integer cpu = Limits.getCpuTime() - cpuBefore;
            Integer contactsAfterSecondRun = sampleContacts().size();
            Boolean moreAfterThird = next.runStep();

            Map<Id, Account> accounts = sampleAccounts();
            List<Contact> contacts = sampleContacts();
            Assert.areEqual(3, accountsAfterFirstRun, 'the first run inserts the parents');
            Assert.areEqual(0, contactsAfterFirstRun, 'children wait for a later run');
            Assert.isNotNull(next, 'the first run queues the next');
            Assert.isTrue(moreAfterSecond, 'a step of 200 leaves more to load');
            Assert.areEqual(200, contactsAfterSecondRun, 'one step inserts at most 200 records');
            Assert.isTrue(
                statements >= 2 && statements < 150,
                'a step of 200 inserts in statements of at most 150 rows: ' + statements
            );
            Assert.isTrue(cpu < PW_SampleDataJob.CPU_MARGIN_MS, 'a step stays within its CPU margin: ' + cpu);
            Assert.isFalse(moreAfterThird, 'the last step ends the chain');
            Assert.areEqual(205, contacts.size(), 'every planned record is loaded');
            for (Contact person : contacts) {
                Assert.isTrue(accounts.containsKey(person.AccountId), 'every parent rule points at a sample record');
            }
        }
    }

    @IsTest
    static void followsTheCountsItIsGiven() {
        System.runAs(admin()) {
            usePlan(205, '{"kind":"const","value":"Sample"}');
            PW_SampleDataJob job = new PW_SampleDataJob(
                '42',
                new Map<String, Integer>{ 'Account' => 0, 'Contact' => 2 }
            );

            Boolean more = job.runStep();
            Boolean afterTheEnd = job.runStep();

            List<Contact> contacts = sampleContacts();
            Assert.isFalse(more, 'two contacts fit in one step');
            Assert.isFalse(afterTheEnd, 'a finished job has nothing to load');
            Assert.areEqual(2, contacts.size(), 'the given count is loaded');
            Assert.isTrue(sampleAccounts().isEmpty(), 'an object counted 0 is skipped');
            // With no parents made the parent rule leaves the lookup empty; the org's own household
            // automation (PPL-003) may still give the person an Account of their own.
            Assert.isFalse(
                sampleAccounts().containsKey(contacts[0].AccountId),
                'with no parents made, the parent rule points at no sample Account'
            );
        }
    }

    @IsTest
    static void aFailedStepStopsTheJobAndIsLogged() {
        System.runAs(admin()) {
            usePlan(5, '{"kind":"blank"}');
            PW_SampleDataJob job = new PW_SampleDataJob('42', null);
            Boolean moreAfterFirst = job.runStep();
            Integer publishedBefore = Limits.getPublishImmediateDML();
            Boolean moreAfterFailure = job.runStep();
            Integer published = Limits.getPublishImmediateDML() - publishedBefore;

            // The log goes out as PW_Error_Log_Event__e after the rollback to the step's savepoint. A
            // test does not deliver an event published after a rollback, so the test checks the
            // publish and the message rather than a PW_Error_Log__c record.
            Assert.isTrue(moreAfterFirst, 'the parents load first');
            Assert.isFalse(moreAfterFailure, 'a failed step ends the chain, so execute queues no further run');
            Assert.areEqual(3, sampleAccounts().size(), 'the step before the failure stays');
            Assert.isTrue(sampleContacts().isEmpty(), 'the failed step inserts nothing');
            Assert.areEqual(1, published, 'the failure is published to the error log once');
            Assert.areEqual(0, PW_ErrorLog.droppedCount(), 'no log entry is dropped');
            Assert.isTrue(
                job.failure.contains('step 2') && job.failure.contains('Contact'),
                'the log names the step and the object: ' + job.failure
            );
        }
    }

    @IsTest
    static void sampleAccountsGetTheBusinessRecordTypeExplicitly() {
        System.runAs(admin()) {
            usePlan(0, '{"kind":"const","value":"Sample"}');
            Boolean more = new PW_SampleDataJob('42', null).runStep();
            Id expected = PW_SampleDataJob.businessAccountType();
            Schema.DescribeSObjectResult account = Account.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED);
            Map<String, SObjectField> fields = account.fields.getMap();
            List<String> columns = new List<String>{ 'Id' };
            for (String name : new List<String>{ 'RecordTypeId', 'IsPersonAccount' }) {
                if (fields.containsKey(name)) {
                    columns.add(name);
                }
            }
            List<SObject> rows = Database.queryWithBinds(
                'SELECT ' + String.join(columns, ', ') + ' FROM Account WHERE PW_Seed_Ref__c LIKE :pattern',
                new Map<String, Object>{ 'pattern' => 'sd-%' },
                AccessLevel.SYSTEM_MODE
            );
            List<Schema.RecordTypeInfo> active = new List<Schema.RecordTypeInfo>();
            for (Schema.RecordTypeInfo info : account.getRecordTypeInfos()) {
                if (info.isActive() && !info.isMaster()) {
                    active.add(info);
                }
            }

            Assert.isFalse(more, 'three accounts and no contacts load in one step');
            Assert.areEqual(3, rows.size(), 'every planned account is loaded');
            Assert.areEqual(active.size() > 1, expected != null, 'a record type is set only when there is a choice');
            List<Id> withoutPersonAccounts = PW_SampleDataJob.businessTypes(false);
            Assert.isTrue(
                withoutPersonAccounts.isEmpty() || withoutPersonAccounts.size() == active.size(),
                'without Person Accounts every active record type counts, when there is more than one'
            );
            for (SObject row : rows) {
                if (expected != null) {
                    Assert.areEqual(expected, row.get('RecordTypeId'), 'the business record type is set explicitly');
                }
                if (columns.contains('IsPersonAccount')) {
                    Assert.areEqual(false, row.get('IsPersonAccount'), 'a sample Account is never a person account');
                }
            }
        }
    }
}
