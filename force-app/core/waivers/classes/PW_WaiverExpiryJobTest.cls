/**
 * Tests for PW_WaiverExpiryJob and Waiver.expireAcceptances (WVR-002): the nightly waiver expiry,
 * in batches of 200, with reminders ahead of expiry.
 */
@IsTest(testFor='ApexClass:PW_WaiverExpiryJob, ApexClass:PW_WaiverSigningSystem')
private class PW_WaiverExpiryJobTest {
    /** Records every templated send instead of sending it. */
    private class MessagingDouble implements PW_IMessagingSendsService {
        public List<PW_TemplatedSendDto> sent = new List<PW_TemplatedSendDto>();

        /**
         * Keeps the sends.
         * @param sends the emails queued
         * @return no results
         */
        public List<PW_RecordResultDto> sendTemplated(List<PW_TemplatedSendDto> sends) {
            sent.addAll(sends);
            return new List<PW_RecordResultDto>();
        }

        /**
         * Not used here.
         * @param asOf ignored
         * @return 0
         */
        public Integer releaseHeldSends(Datetime asOf) {
            return 0;
        }
    }

    private static User admin() {
        return new User(Id = UserInfo.getUserId());
    }

    private static MessagingDouble messaging() {
        MessagingDouble outbox = new MessagingDouble();
        PW_ServiceRegistry.setOverride('PW_MessagingSendsService', outbox);
        return outbox;
    }

    private static Id activeTemplateId() {
        return PW_TestDataFactoryCompliance.waiverTemplate()
            .put('Name', 'Warehouse Waiver')
            .put('PW_Status__c', 'Active')
            .insertOne()
            .Id;
    }

    private static Integer expiredCount() {
        return [SELECT COUNT() FROM PW_Waiver_Acceptance__c WHERE PW_Status__c = 'Expired' WITH SYSTEM_MODE];
    }

    @IsTest
    static void oneBatchExpires200SignaturesWithinBudget() {
        System.runAs(admin()) {
            Id templateId = activeTemplateId();
            List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
            for (Contact each : PW_TestDataFactory.createContacts(200)) {
                rows.add(
                    new Map<SObjectField, Object>{
                        PW_Waiver_Acceptance__c.PW_Contact__c => each.Id,
                        PW_Waiver_Acceptance__c.PW_Waiver_Template__c => templateId,
                        PW_Waiver_Acceptance__c.PW_Status__c => 'Valid',
                        PW_Waiver_Acceptance__c.PW_Expires_On__c => Date.today().addDays(-1)
                    }
                );
            }
            List<PW_Waiver_Acceptance__c> signatures = PW_TestDataFactoryCompliance.waiverAcceptance().insertRows(rows);
            MessagingDouble outbox = messaging();

            Test.startTest();
            new PW_WaiverExpiryJob().execute(null, signatures);
            Integer queries = Limits.getQueries();
            Integer dml = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            Test.stopTest();

            Assert.areEqual(200, expiredCount(), 'All 200 expired');
            Assert.areEqual(0, outbox.sent.size(), 'Lapsed signatures get no reminder');
            Assert.isTrue(queries <= 3, 'Within 3 SOQL: ' + queries);
            Assert.isTrue(dml <= 2, 'Within 2 DML: ' + dml);
            Assert.isTrue(cpu <= 8000, 'Within 8000 ms CPU: ' + cpu);
        }
    }

    @IsTest
    static void theScheduledJobRunsTheBatch() {
        System.runAs(admin()) {
            PW_TestDataFactoryCompliance.waiverAcceptance()
                .withWaiverTemplate(activeTemplateId())
                .withStatus('Valid')
                .withExpiresOn(Date.today().addDays(-3))
                .insertOne();
            messaging();
            PW_WaiverExpiryJob job = new PW_WaiverExpiryJob();

            Test.startTest();
            job.execute((SchedulableContext) null);
            Test.stopTest();

            Assert.areEqual('0 0 2 * * ?', job.cronExpression(), 'Nightly at 2:00');
            Assert.areEqual(1, expiredCount(), 'The batch expired it');
        }
    }

    @IsTest
    static void theServiceExpiresLapsedSignaturesAndRemindsAhead() {
        System.runAs(admin()) {
            Id templateId = activeTemplateId();
            List<Contact> people = PW_TestDataFactory.createContacts(3);
            List<Date> lastDays = new List<Date>{
                Date.today().addDays(-1),
                Date.today().addDays(30),
                Date.today().addMonths(6)
            };
            for (Integer index = 0; index < 3; index++) {
                PW_TestDataFactoryCompliance.waiverAcceptance()
                    .withContact(people[index].Id)
                    .withWaiverTemplate(templateId)
                    .withStatus('Valid')
                    .withExpiresOn(lastDays[index])
                    .insertOne();
            }
            MessagingDouble outbox = messaging();

            Test.startTest();
            Integer expired = new PW_WaiverSigningService().expireAcceptances(null);
            Integer queries = Limits.getQueries();
            Integer dml = Limits.getDmlStatements();
            Test.stopTest();

            Assert.areEqual(1, expired, 'The lapsed one');
            Assert.areEqual(1, expiredCount(), 'Only it is Expired');
            Assert.areEqual(1, outbox.sent.size(), 'One reminder');
            Assert.areEqual(people[1].Id, outbox.sent[0].contactId, 'To the one ending in 30 days');
            Assert.areEqual('PW_Waiver_Expiring', outbox.sent[0].templateKey, 'The expiring email');
            Assert.areEqual('Warehouse Waiver', outbox.sent[0].mergeValues.get('waiverName'), 'Naming the waiver');
            Assert.isTrue(outbox.sent[0].mergeValues.containsKey('signLink'), 'With a link to sign again');
            Assert.isTrue(queries <= 3, 'Within 3 SOQL: ' + queries);
            Assert.isTrue(dml <= 2, 'Within 2 DML: ' + dml);
        }
    }
}
