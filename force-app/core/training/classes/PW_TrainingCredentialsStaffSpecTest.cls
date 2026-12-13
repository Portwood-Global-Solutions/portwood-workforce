// TRN-006 catch-up for TRN-002, written apart from the code from score/contracts/training.yaml and the
// @card:TRN-002 staff and system scenarios in score/acceptance/trn.feature: listCredentialsToVerify,
// decideCredentials, expireCredentials, and PW_CredentialExpiryJob.
@IsTest(testFor='ApexClass:PW_TrainingCredentialsService, ApexClass:PW_CredentialExpiryJob')
private class PW_TrainingCredentialsStaffSpecTest {
    private static final String VALIDATION = 'PW_Error_Validation';
    private static final String TOO_MANY = 'PW_Error_Too_Many';
    private static final String APPROVED = 'PW_Proof_Approved';
    private static final String DECLINED = 'PW_Proof_Declined';
    private static final String EXPIRED = 'PW_Proof_Expired';
    private static final String EXPIRING = 'PW_Proof_Expiring';
    private static final Integer MANY = 200;

    /**
     * Stands in for Messaging.sendTemplated and records what would be sent.
     */
    private class RecordingSends implements PW_IMessagingSendsService {
        final List<PW_TemplatedSendDto> sent = new List<PW_TemplatedSendDto>();

        /**
         * Records the sends and answers success for each.
         * @param sends the sends
         * @return one successful result per send
         */
        public List<PW_RecordResultDto> sendTemplated(List<PW_TemplatedSendDto> sends) {
            List<PW_RecordResultDto> results = new List<PW_RecordResultDto>();
            for (PW_TemplatedSendDto send : sends) {
                sent.add(send);
                PW_RecordResultDto result = new PW_RecordResultDto();
                result.success = true;
                results.add(result);
            }
            return results;
        }

        /**
         * Sends nothing.
         * @param asOf ignored
         * @return zero
         */
        public Integer releaseHeldSends(Datetime asOf) {
            return 0;
        }

        /**
         * The Contacts sent one template.
         * @param templateKey the template
         * @return their Ids
         */
        public Set<Id> to(String templateKey) {
            Set<Id> contactIds = new Set<Id>();
            for (PW_TemplatedSendDto send : sent) {
                if (send.templateKey == templateKey) {
                    contactIds.add(send.contactId);
                }
            }
            return contactIds;
        }
    }

    private static RecordingSends recordSends() {
        RecordingSends sends = new RecordingSends();
        PW_ServiceRegistry.setOverride('PW_MessagingSendsService', sends);
        return sends;
    }

    private static PW_ITrainingCredentialsService service() {
        return PW_TrainingServices.credentials();
    }

    private static User coordinator() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
    }

    // One Certification per Contact, each with the given status and Expires On.
    private static List<PW_Qualification__c> credentials(List<Contact> people, String status, Date expiresOn) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Contact person : people) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Qualification__c.PW_Contact__c => person.Id,
                    PW_Qualification__c.PW_Qualification_Type__c => 'Certification',
                    PW_Qualification__c.PW_Qualification_Name__c => 'First Aid Card',
                    PW_Qualification__c.PW_Status__c => status,
                    PW_Qualification__c.PW_Issued_On__c => Date.today().addYears(-1),
                    PW_Qualification__c.PW_Expires_On__c => expiresOn
                }
            );
        }
        return PW_TestDataFactoryCompliance.qualification().insertRows(rows);
    }

    private static PW_Qualification__c credential(Contact person, String status, Date expiresOn) {
        return credentials(new List<Contact>{ person }, status, expiresOn)[0];
    }

    // One credential of a type, with the issued date staff see.
    private static PW_Qualification__c typed(Contact person, String type, String status) {
        return PW_TestDataFactoryCompliance.qualification()
            .put('PW_Contact__c', person.Id)
            .put('PW_Qualification_Type__c', type)
            .put('PW_Qualification_Name__c', type + ' card')
            .put('PW_Status__c', status)
            .put('PW_Issued_On__c', Date.today().addMonths(-1))
            .insertOne();
    }

    private static PW_CredentialDecisionDto decision(List<Id> credentialIds, String status, String note) {
        PW_CredentialDecisionDto result = new PW_CredentialDecisionDto();
        result.credentialIds = credentialIds;
        result.status = status;
        result.note = note;
        return result;
    }

    private static String refusalOf(PW_CredentialDecisionDto input) {
        try {
            service().decideCredentials(input);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    // The nightly job runs as the user who scheduled it: here, the test's own admin user.
    private static User nightly() {
        return new User(Id = UserInfo.getUserId());
    }

    private static List<Id> idsOf(List<SObject> records) {
        return new List<Id>(new Map<Id, SObject>(records).keySet());
    }

    private static Map<Id, PW_Qualification__c> reread(List<Id> credentialIds) {
        return new Map<Id, PW_Qualification__c>(
            [
                SELECT PW_Status__c, PW_Expires_On__c, PW_Verified_By__c, PW_Verified_On__c
                FROM PW_Qualification__c
                WHERE Id IN :credentialIds
            ]
        );
    }

    private static Integer withStatus(String status) {
        return [SELECT COUNT() FROM PW_Qualification__c WHERE PW_Status__c = :status];
    }

    // --- listCredentialsToVerify --------------------------------------------------------------------

    @IsTest
    static void uploadedCredentialsWaitingForStaff() {
        List<PW_CredentialViewDto> views;
        Integer queries;
        List<Contact> people = PW_TestDataFactoryPeople.contact().insertMany(4);
        PW_Qualification__c ana = typed(people[0], 'Certification', 'Pending');
        PW_Qualification__c ben = typed(people[1], 'License', 'Pending');
        typed(people[2], 'Training', 'Valid');
        typed(people[3], 'Certification', 'Failed');
        System.runAs(coordinator()) {
            Test.startTest();
            views = service().listCredentialsToVerify();
            queries = Limits.getQueries();
            Test.stopTest();
        }
        Assert.isTrue(queries <= 2, 'listCredentialsToVerify should stay within 2 SOQL queries, used ' + queries);
        Assert.areEqual(2, views.size(), 'Only the two Pending uploads');
        Map<Id, PW_CredentialViewDto> byId = new Map<Id, PW_CredentialViewDto>();
        for (PW_CredentialViewDto view : views) {
            byId.put(view.credentialId, view);
            Assert.areEqual('Pending', view.status, 'Pending');
            Assert.isNotNull(view.contactName, 'The person\'s name');
            Assert.isNotNull(view.issuedOn, 'issuedOn');
        }
        Assert.areEqual(new Set<Id>{ ana.Id, ben.Id }, byId.keySet(), 'Ana\'s and Ben\'s credentials');
        Assert.areEqual('Certification', byId.get(ana.Id).credentialType, 'Ana\'s type');
        Assert.areEqual('License', byId.get(ben.Id).credentialType, 'Ben\'s type');
        Assert.areEqual(people[0].Id, byId.get(ana.Id).contactId, 'Ana\'s contactId');
    }

    @IsTest
    static void credentialsToCheckShowsNothingToAUserWithoutAPortwoodPermissionSet() {
        PW_Qualification__c ana = credential(PW_TestDataFactoryPeople.contact().insertOne(), 'Pending', null);
        User nobody = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        List<PW_CredentialViewDto> views = new List<PW_CredentialViewDto>();
        System.runAs(nobody) {
            try {
                views = service().listCredentialsToVerify();
            } catch (Exception error) {
                views = new List<PW_CredentialViewDto>();
            }
        }
        Assert.areEqual(0, views.size(), 'No credentials, or the call is refused');
        Assert.areEqual('Pending', reread(new List<Id>{ ana.Id }).get(ana.Id).PW_Status__c, 'Unchanged');
    }

    // --- decideCredentials --------------------------------------------------------------------------

    @IsTest
    static void verifyOrFailUploadedCredentials() {
        RecordingSends sends = recordSends();
        List<Contact> people = PW_TestDataFactoryPeople.contact().insertMany(2);
        PW_Qualification__c ana = credential(people[0], 'Pending', null);
        PW_Qualification__c ben = credential(people[1], 'Pending', null);
        User staff = coordinator();
        List<PW_RecordResultDto> results;
        Datetime before = Datetime.now().addSeconds(-1);
        System.runAs(staff) {
            results = service().decideCredentials(decision(new List<Id>{ ana.Id }, 'Valid', null));
        }
        Map<Id, PW_Qualification__c> saved = reread(new List<Id>{ ana.Id, ben.Id });
        Assert.areEqual('Valid', saved.get(ana.Id).PW_Status__c, 'Ana is Valid');
        Assert.areEqual(staff.Id, saved.get(ana.Id).PW_Verified_By__c, 'Verified By the coordinator');
        Assert.isTrue(saved.get(ana.Id).PW_Verified_On__c >= before, 'Verified On now');
        Assert.areEqual('Pending', saved.get(ben.Id).PW_Status__c, 'Ben is still Pending');
        Assert.areEqual(new Set<Id>{ people[0].Id }, sends.to(APPROVED), 'The approved email goes to Ana');
        Assert.areEqual(1, results.size(), 'One result');
        Assert.isTrue(results[0].success, 'It succeeds');
    }

    @IsTest
    static void approvingSetsExpiresOnWhenGiven() {
        PW_Qualification__c ana = credential(PW_TestDataFactoryPeople.contact().insertOne(), 'Pending', null);
        PW_CredentialDecisionDto approve = decision(new List<Id>{ ana.Id }, 'Valid', null);
        approve.expiresOn = Date.today().addMonths(23);
        recordSends();
        System.runAs(coordinator()) {
            service().decideCredentials(approve);
        }
        Assert.areEqual(
            Date.today().addMonths(23),
            reread(new List<Id>{ ana.Id }).get(ana.Id).PW_Expires_On__c,
            'Expires On is set from the decision'
        );
    }

    @IsTest
    static void failingACredentialWithAReasonTellsThePersonWhy() {
        RecordingSends sends = recordSends();
        Contact ben = PW_TestDataFactoryPeople.contact().insertOne();
        PW_Qualification__c card = credential(ben, 'Pending', null);
        User staff = coordinator();
        System.runAs(staff) {
            service().decideCredentials(decision(new List<Id>{ card.Id }, 'Failed', 'The photo is too blurry to read'));
        }
        PW_Qualification__c saved = reread(new List<Id>{ card.Id }).get(card.Id);
        Assert.areEqual('Failed', saved.PW_Status__c, 'Ben\'s credential is Failed');
        Assert.areEqual(staff.Id, saved.PW_Verified_By__c, 'Verified By the coordinator');
        Assert.isNotNull(saved.PW_Verified_On__c, 'Verified On now');
        Assert.areEqual(new Set<Id>{ ben.Id }, sends.to(DECLINED), 'The declined email goes to Ben');
        Assert.isTrue(
            JSON.serialize(sends.sent).contains('The photo is too blurry to read'),
            'The email carries the note'
        );
    }

    @IsTest
    static void decideIsRefusedWithoutANoteOrForMoreThan200() {
        RecordingSends sends = recordSends();
        List<PW_Qualification__c> pending = credentials(
            PW_TestDataFactoryPeople.contact().insertMany(MANY + 1),
            'Pending',
            null
        );
        String noNote;
        String blankNote;
        String tooMany;
        System.runAs(coordinator()) {
            noNote = refusalOf(decision(new List<Id>{ pending[0].Id }, 'Failed', null));
            blankNote = refusalOf(decision(new List<Id>{ pending[0].Id }, 'Failed', '  '));
            tooMany = refusalOf(decision(idsOf(pending), 'Valid', null));
        }
        Assert.areEqual(VALIDATION, noNote, 'A decline needs a note');
        Assert.areEqual(VALIDATION, blankNote, 'A blank note is no note');
        Assert.areEqual(TOO_MANY, tooMany, 'More than 200 at once is refused');
        Assert.areEqual(MANY + 1, withStatus('Pending'), 'Every credential is still Pending');
        Assert.areEqual(0, sends.sent.size(), 'No email is queued');
    }

    @IsTest
    static void verifyTwoHundredUploadedCredentialsInOneCall() {
        RecordingSends sends = recordSends();
        List<Id> pending = idsOf(credentials(PW_TestDataFactoryPeople.contact().insertMany(MANY), 'Pending', null));
        Integer queries;
        Integer saves;
        Integer cpu;
        System.runAs(coordinator()) {
            Test.startTest();
            Integer started = Limits.getCpuTime();
            service().decideCredentials(decision(pending, 'Valid', null));
            cpu = Limits.getCpuTime() - started;
            queries = Limits.getQueries();
            saves = Limits.getDmlStatements();
            Test.stopTest();
        }
        Assert.areEqual(MANY, withStatus('Valid'), 'All 200 are Valid');
        Assert.areEqual(MANY, sends.to(APPROVED).size(), '200 approved emails');
        Assert.isTrue(queries <= 3, 'decideCredentials should stay within 3 SOQL queries, used ' + queries);
        Assert.isTrue(saves <= 2, 'decideCredentials should stay within 2 DML statements, used ' + saves);
        Assert.isTrue(cpu <= 1000, 'decideCredentials should stay within 1000 ms CPU, used ' + cpu);
    }

    // --- expireCredentials --------------------------------------------------------------------------

    @IsTest
    static void nightlyExpireLapsedCredentialsAndRemindAhead() {
        RecordingSends sends = recordSends();
        List<Contact> people = PW_TestDataFactoryPeople.contact().insertMany(4);
        Date today = Date.today();
        PW_Qualification__c ana = credential(people[0], 'Valid', today.addDays(-1));
        PW_Qualification__c ben = credential(people[1], 'Valid', today.addDays(30));
        PW_Qualification__c cara = credential(people[2], 'Valid', today.addMonths(6));
        PW_Qualification__c dev = credential(people[3], 'Failed', today.addMonths(-2));
        PW_Course_Enrollment__c anaCourse = PW_TestDataFactoryTraining.courseEnrollment()
            .withContact(people[0].Id)
            .withStatus('Passed')
            .put('PW_Expires_On__c', today.addDays(-1))
            .insertOne();
        Integer expiredCount;
        System.runAs(nightly()) {
            Test.startTest();
            expiredCount = service().expireCredentials(today);
            Test.stopTest();
        }
        Map<Id, PW_Qualification__c> saved = reread(new List<Id>{ ana.Id, ben.Id, cara.Id, dev.Id });
        Assert.areEqual('Expired', saved.get(ana.Id).PW_Status__c, 'Ana\'s card is Expired');
        Assert.areEqual(
            'Expired',
            [SELECT PW_Status__c FROM PW_Course_Enrollment__c WHERE Id = :anaCourse.Id].PW_Status__c,
            'Ana\'s enrollment is Expired'
        );
        Assert.areEqual('Valid', saved.get(ben.Id).PW_Status__c, 'Ben is still Valid');
        Assert.areEqual('Valid', saved.get(cara.Id).PW_Status__c, 'Cara is still Valid');
        Assert.areEqual('Failed', saved.get(dev.Id).PW_Status__c, 'Dev is still Failed');
        Assert.isTrue(sends.to(EXPIRED).contains(people[0].Id), 'Ana gets the expired email');
        Assert.areEqual(new Set<Id>{ people[1].Id }, sends.to(EXPIRING), 'Only Ben gets the expiring-soon email');
        Assert.isFalse(sends.to(EXPIRED).contains(people[2].Id), 'No email for Cara');
        Assert.areEqual(2, expiredCount, 'Two records expired');
    }

    @IsTest
    static void theNightlyJobExpiresTwoHundredCredentialsInOneBatch() {
        RecordingSends sends = recordSends();
        credentials(PW_TestDataFactoryPeople.contact().insertMany(MANY), 'Valid', Date.today().addDays(-1));
        Integer queries;
        Integer saves;
        Integer cpu;
        PW_CredentialExpiryJob job = new PW_CredentialExpiryJob();
        List<SObject> batch = new List<SObject>();
        Database.QueryLocatorIterator rows = job.start(null).iterator();
        while (rows.hasNext() && batch.size() < PW_CredentialExpiryJob.BATCH_SIZE) {
            batch.add(rows.next());
        }
        System.runAs(nightly()) {
            Test.startTest();
            Integer started = Limits.getCpuTime();
            job.execute(null, batch);
            cpu = Limits.getCpuTime() - started;
            queries = Limits.getQueries();
            saves = Limits.getDmlStatements();
            Test.stopTest();
        }
        Assert.areEqual(PW_CredentialExpiryJob.BATCH_SIZE, MANY, 'The job runs 200 at a time');
        Assert.areEqual(MANY, withStatus('Expired'), 'All 200 are Expired');
        Assert.areEqual(MANY, sends.to(EXPIRED).size(), '200 expired emails');
        Assert.isTrue(queries <= 3, 'One batch should stay within 3 SOQL queries, used ' + queries);
        Assert.isTrue(saves <= 3, 'One batch should stay within 3 DML statements, used ' + saves);
        Assert.isTrue(cpu <= 8000, 'One batch should stay within 8000 ms CPU, used ' + cpu);
    }

    @IsTest
    static void theNightlyJobRunsEndToEnd() {
        recordSends();
        credentials(PW_TestDataFactoryPeople.contact().insertMany(3), 'Valid', Date.today().addDays(-1));
        System.runAs(nightly()) {
            Test.startTest();
            Database.executeBatch(new PW_CredentialExpiryJob(), PW_CredentialExpiryJob.BATCH_SIZE);
            Test.stopTest();
        }
        Assert.areEqual(3, withStatus('Expired'), 'The batch expires every lapsed credential');
    }
}
