/**
 * Tests for PW_CredentialExpiryJob (TRN-002): the nightly job joins the job catalog and expires
 * credentials and enrollments in batches of 200.
 */
@IsTest(testFor='ApexClass:PW_CredentialExpiryJob')
private class PW_CredentialExpiryJobTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    /** Records every templated send instead of sending it. */
    private class MessagingDouble implements PW_IMessagingSendsService {
        public List<PW_TemplatedSendDto> sent = new List<PW_TemplatedSendDto>();

        /**
         * Keeps the sends for the test to check.
         * @param sends the emails the job queued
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

    @IsTest
    static void theJobRunsNightlyAt230AndJoinsTheCatalog() {
        System.runAs(runner()) {
            PW_CredentialExpiryJob job = new PW_CredentialExpiryJob();
            Assert.areEqual('0 30 2 * * ?', job.cronExpression(), 'Nightly at 2:30');
            Test.startTest();
            Id triggerId = System.schedule('PW credential expiry test', job.cronExpression(), job);
            Test.stopTest();
            Assert.isNotNull(triggerId, 'The job can be scheduled');
        }
    }

    @IsTest
    static void oneBatchExpiresTwoHundredCredentials() {
        MessagingDouble messaging = new MessagingDouble();
        PW_ServiceRegistry.setOverride('PW_MessagingSendsService', messaging);
        System.runAs(runner()) {
            List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
            for (Contact person : PW_TestDataFactory.createContacts(200)) {
                rows.add(new Map<SObjectField, Object>{ PW_Qualification__c.PW_Contact__c => person.Id });
            }
            PW_TestDataFactoryCompliance.qualification()
                .withStatus('Valid')
                .withExpiresOn(Date.today().addDays(-1))
                .insertRows(rows);

            Test.startTest();
            Database.executeBatch(new PW_CredentialExpiryJob(), PW_CredentialExpiryJob.BATCH_SIZE);
            Test.stopTest();
        }
        Assert.areEqual(
            200,
            [SELECT COUNT() FROM PW_Qualification__c WHERE PW_Status__c = 'Expired' WITH SYSTEM_MODE],
            'All 200 should be Expired'
        );
        Assert.areEqual(200, messaging.sent.size(), '200 expired emails');
        Assert.areEqual('PW_Proof_Expired', messaging.sent[0].templateKey, 'The expired email');
    }

    @IsTest
    static void theEnrollmentStageExpiresLapsedPasses() {
        System.runAs(runner()) {
            PW_Course__c course = PW_TestDataFactoryTraining.course().insertOne();
            PW_TestDataFactoryTraining.courseEnrollment()
                .withCourse(course.Id)
                .withStatus('Passed')
                .put('PW_Expires_On__c', Date.today().addDays(-1))
                .insertMany(3);

            Test.startTest();
            Database.executeBatch(new PW_CredentialExpiryJob(1, Date.today()), PW_CredentialExpiryJob.BATCH_SIZE);
            Test.stopTest();
        }
        Assert.areEqual(
            3,
            [SELECT COUNT() FROM PW_Course_Enrollment__c WHERE PW_Status__c = 'Expired' WITH SYSTEM_MODE],
            'Each lapsed pass should be Expired'
        );
    }
}
