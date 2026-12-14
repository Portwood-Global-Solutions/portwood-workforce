/**
 * Tests for PW_TrainingCredentialsService (TRN-002): staff check uploaded credentials, volunteers
 * upload and list their own, and the nightly run expires lapsed ones.
 */
@IsTest(testFor='ApexClass:PW_TrainingCredentialsService, ApexClass:PW_TrainingCredentialsSystem')
private class PW_TrainingCredentialsServiceTest {
    private static User coordinator() {
        return PW_TestDataFactory.user().withPermissionSetGroup('PW_Coordinator').insertOne();
    }

    private static PW_Identity signedIn(Id contactId) {
        return new PW_Identity(contactId, PW_Identity.MODE_MAGIC_LINK, null);
    }

    // An upload of a file of the given size.
    private static PW_CredentialUploadDto upload(String credentialType, String name, Integer bytes) {
        PW_CredentialUploadDto upload = new PW_CredentialUploadDto();
        upload.credentialType = credentialType;
        upload.name = name;
        upload.issuedOn = Date.today().addMonths(-1);
        upload.expiresOn = Date.today().addMonths(23);
        upload.file = new PW_FileInputDto();
        upload.file.fileName = 'first-aid.pdf';
        upload.file.fileBase64 = EncodingUtil.base64Encode(Blob.valueOf('x'.repeat(bytes)));
        return upload;
    }

    private static PW_Qualification__c pending(Id contactId, String name) {
        return PW_TestDataFactoryCompliance.qualification()
            .withContact(contactId)
            .withStatus('Pending')
            .put('PW_Qualification_Type__c', 'Certification')
            .put('PW_Qualification_Name__c', name)
            .insertOne();
    }

    private static PW_CredentialDecisionDto decision(List<Id> credentialIds, String status, String note) {
        PW_CredentialDecisionDto decision = new PW_CredentialDecisionDto();
        decision.credentialIds = credentialIds;
        decision.status = status;
        decision.note = note;
        return decision;
    }

    private static PW_Qualification__c reload(Id credentialId) {
        return [
            SELECT PW_Status__c, PW_Verified_By__c, PW_Verified_On__c, PW_Expires_On__c
            FROM PW_Qualification__c
            WHERE Id = :credentialId
            WITH SYSTEM_MODE
        ];
    }

    private static Integer credentialCount() {
        return [SELECT COUNT() FROM PW_Qualification__c WITH SYSTEM_MODE LIMIT 10000];
    }

    /** Records every templated send instead of sending it. */
    private class MessagingDouble implements PW_IMessagingSendsService {
        public List<PW_TemplatedSendDto> sent = new List<PW_TemplatedSendDto>();

        /**
         * Keeps the sends for the test to check.
         * @param sends the emails the service queued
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

    private static MessagingDouble useMessagingDouble() {
        MessagingDouble messaging = new MessagingDouble();
        PW_ServiceRegistry.setOverride('PW_MessagingSendsService', messaging);
        return messaging;
    }

    /** Calls a service operation and answers the label key it was refused with, or null. */
    private class Refusal {
        private final PW_TrainingCredentialsService service = new PW_TrainingCredentialsService();

        String ofDecide(PW_CredentialDecisionDto decision) {
            try {
                service.decideCredentials(decision);
            } catch (PW_Exception error) {
                return error.getLabelKey();
            }
            return null;
        }

        String ofUpload(PW_Identity identity, PW_CredentialUploadDto upload) {
            try {
                service.uploadCredential(identity, upload);
            } catch (PW_Exception error) {
                return error.getLabelKey();
            }
            return null;
        }

        String ofList(PW_Identity identity) {
            try {
                service.listMyCredentials(identity);
            } catch (PW_Exception error) {
                return error.getLabelKey();
            }
            return null;
        }
    }

    // listCredentialsToVerify -------------------------------------------------------------------

    @IsTest
    static void listCredentialsToVerifyShowsPendingCredentialsWithTheirFiles() {
        System.runAs(coordinator()) {
            List<Contact> people = PW_TestDataFactory.createContacts(4);
            PW_TrainingCredentialsService service = new PW_TrainingCredentialsService();
            service.uploadCredential(signedIn(people[0].Id), upload('Certification', 'First Aid Card', 100));
            service.uploadCredential(signedIn(people[1].Id), upload('License', 'Food Handler', 100));
            PW_TestDataFactoryCompliance.qualification().withContact(people[2].Id).withStatus('Valid').insertOne();
            PW_TestDataFactoryCompliance.qualification().withContact(people[3].Id).withStatus('Failed').insertOne();

            Test.startTest();
            List<PW_CredentialViewDto> views = service.listCredentialsToVerify();
            Integer queries = Limits.getQueries();
            Test.stopTest();

            Assert.areEqual(2, views.size(), 'Only the 2 Pending credentials should be listed');
            Assert.areEqual('First Aid Card', views[0].name, 'Ana\'s card comes first');
            Assert.areEqual('Food Handler', views[1].name, 'Then Ben\'s');
            Assert.areEqual('Pending', views[0].status, 'It is waiting for staff');
            Assert.areEqual('Certification', views[0].credentialType, 'The type should be shown');
            Assert.isNotNull(views[0].contactName, 'The person\'s name should be shown');
            Assert.isNotNull(views[0].issuedOn, 'Issued On should be shown');
            Assert.isNotNull(views[0].expiresOn, 'Expires On should be shown');
            Assert.areEqual('first-aid.pdf', views[0].file.fileName, 'The proof file should be linked');
            Assert.isTrue(views[0].file.downloadUrl.endsWith(views[0].file.contentVersionId), 'The link downloads it');
            Assert.isTrue(queries <= 2, 'listCredentialsToVerify should stay within 2 SOQL, used ' + queries);
        }
    }

    @IsTest
    static void listCredentialsToVerifyShowsNothingWithoutAPortwoodPermissionSet() {
        PW_Qualification__c credential = pending(PW_TestDataFactory.createContacts(1)[0].Id, 'First Aid Card');
        System.runAs(PW_TestDataFactory.user().insertOne()) {
            Assert.areEqual(
                0,
                new PW_TrainingCredentialsService().listCredentialsToVerify().size(),
                'A user without Portwood access should see nothing'
            );
        }
        Assert.areEqual('Pending', reload(credential.Id).PW_Status__c, 'The credential should not change');
    }

    // decideCredentials -------------------------------------------------------------------------

    @IsTest
    static void decideCredentialsApprovesAndTellsThePerson() {
        MessagingDouble messaging = useMessagingDouble();
        User staff = coordinator();
        Id anaCard;
        Id benCard;
        System.runAs(staff) {
            List<Contact> people = PW_TestDataFactory.createContacts(2);
            anaCard = pending(people[0].Id, 'First Aid Card').Id;
            benCard = pending(people[1].Id, 'Food Handler').Id;
            PW_CredentialDecisionDto approve = decision(new List<Id>{ anaCard }, 'Valid', null);
            approve.expiresOn = Date.today().addYears(2);

            Test.startTest();
            List<PW_RecordResultDto> results = new PW_TrainingCredentialsService().decideCredentials(approve);
            Test.stopTest();

            Assert.areEqual(1, results.size(), 'One result');
            Assert.isTrue(results[0].success, 'The approval should be saved: ' + results[0].errorKey);
            Assert.areEqual(people[0].Id, messaging.sent[0].contactId, 'Ana should be told');
        }
        PW_Qualification__c approved = reload(anaCard);
        Assert.areEqual('Valid', approved.PW_Status__c, 'Ana\'s card should be Valid');
        Assert.areEqual(staff.Id, approved.PW_Verified_By__c, 'Verified By is the coordinator');
        Assert.isNotNull(approved.PW_Verified_On__c, 'Verified On should be set');
        Assert.areEqual(Date.today().addYears(2), approved.PW_Expires_On__c, 'Expires On should be set');
        Assert.areEqual('Pending', reload(benCard).PW_Status__c, 'Ben\'s card should still be Pending');
        Assert.areEqual(1, messaging.sent.size(), 'One email');
        Assert.areEqual('PW_Proof_Approved', messaging.sent[0].templateKey, 'The approved email');
        Assert.areEqual('First Aid Card', messaging.sent[0].mergeValues.get('credentialName'), 'It names the card');
    }

    @IsTest
    static void failingACredentialTellsThePersonWhy() {
        MessagingDouble messaging = useMessagingDouble();
        Id benCard;
        System.runAs(coordinator()) {
            benCard = pending(PW_TestDataFactory.createContacts(1)[0].Id, 'Food Handler').Id;
            List<PW_RecordResultDto> results = new PW_TrainingCredentialsService()
                .decideCredentials(decision(new List<Id>{ benCard }, 'Failed', 'The photo is too blurry to read'));
            Assert.isTrue(results[0].success, 'The decline should be saved');
        }
        PW_Qualification__c failed = reload(benCard);
        Assert.areEqual('Failed', failed.PW_Status__c, 'Ben\'s card should be Failed');
        Assert.isNotNull(failed.PW_Verified_By__c, 'Verified By should be set');
        Assert.areEqual('PW_Proof_Declined', messaging.sent[0].templateKey, 'The declined email');
        Assert.areEqual(
            'The photo is too blurry to read',
            messaging.sent[0].mergeValues.get('note'),
            'The email carries the note'
        );
    }

    @IsTest
    static void decideCredentialsRefusesBadDecisions() {
        MessagingDouble messaging = useMessagingDouble();
        Id benCard;
        System.runAs(coordinator()) {
            List<Contact> people = PW_TestDataFactory.createContacts(2);
            benCard = pending(people[0].Id, 'Food Handler').Id;
            Id validCard = PW_TestDataFactoryCompliance.qualification()
                .withContact(people[1].Id)
                .withStatus('Valid')
                .insertOne()
                .Id;
            Refusal refusal = new Refusal();
            List<Id> twoHundredOne = new List<Id>();
            for (Integer index = 0; index < 201; index++) {
                twoHundredOne.add(benCard);
            }
            Map<String, PW_CredentialDecisionDto> refusals = new Map<String, PW_CredentialDecisionDto>{
                'a decline with no note' => decision(new List<Id>{ benCard }, 'Failed', ' '),
                'a status other than Valid or Failed' => decision(new List<Id>{ benCard }, 'Expired', 'Old'),
                'the same credential twice' => decision(new List<Id>{ benCard, benCard }, 'Valid', null),
                'no credentials' => decision(null, 'Valid', null),
                'a note over 1000 characters' => decision(new List<Id>{ benCard }, 'Failed', 'x'.repeat(1001))
            };
            for (String reason : refusals.keySet()) {
                Assert.areEqual(
                    PW_Exception.LABEL_VALIDATION,
                    refusal.ofDecide(refusals.get(reason)),
                    'Refuse ' + reason
                );
            }
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, refusal.ofDecide(null), 'Refuse no decision');
            Assert.areEqual(
                'PW_Error_Too_Many',
                refusal.ofDecide(decision(twoHundredOne, 'Valid', null)),
                '201 credentials should be refused'
            );
            List<PW_RecordResultDto> results = new PW_TrainingCredentialsService()
                .decideCredentials(decision(new List<Id>{ validCard, people[0].Id }, 'Valid', null));
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, results[0].errorKey, 'Only Pending ones can be decided');
            Assert.areEqual('PW_Error_Not_Found', results[1].errorKey, 'A Contact Id is not a credential');
        }
        Assert.areEqual('Pending', reload(benCard).PW_Status__c, 'Ben\'s card should still be Pending');
        Assert.areEqual(0, messaging.sent.size(), 'No email should be queued');
    }

    @IsTest
    static void approveTwoHundredCredentialsInOneCall() {
        MessagingDouble messaging = useMessagingDouble();
        System.runAs(coordinator()) {
            List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
            for (Contact person : PW_TestDataFactory.createContacts(200)) {
                rows.add(new Map<SObjectField, Object>{ PW_Qualification__c.PW_Contact__c => person.Id });
            }
            List<Id> ids = new List<Id>(
                new Map<Id, PW_Qualification__c>(
                        PW_TestDataFactoryCompliance.qualification().withStatus('Pending').insertRows(rows)
                    )
                    .keySet()
            );

            Test.startTest();
            List<PW_RecordResultDto> results = new PW_TrainingCredentialsService()
                .decideCredentials(decision(ids, 'Valid', null));
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            Test.stopTest();

            Assert.areEqual(200, results.size(), 'One result per credential');
            Assert.isTrue(queries <= 2, 'decideCredentials should stay within 2 SOQL, used ' + queries);
            Assert.isTrue(statements <= 2, 'decideCredentials should stay within 2 DML, used ' + statements);
            Assert.isTrue(cpu <= 1000, 'decideCredentials should stay within 1000 ms CPU, used ' + cpu);
        }
        Assert.areEqual(
            200,
            [SELECT COUNT() FROM PW_Qualification__c WHERE PW_Status__c = 'Valid' WITH SYSTEM_MODE],
            'All 200 should be Valid'
        );
        Assert.areEqual(200, messaging.sent.size(), '200 approved emails');
    }

    // uploadCredential and listMyCredentials ----------------------------------------------------

    @IsTest
    static void uploadCredentialSavesAPendingCredentialWithItsFile() {
        System.runAs(coordinator()) {
            Contact ana = PW_TestDataFactory.createContacts(1)[0];
            PW_CredentialUploadDto upload = upload('Certification', 'First Aid Card', 200 * 1024);

            Test.startTest();
            PW_CredentialViewDto view = new PW_TrainingCredentialsService().uploadCredential(signedIn(ana.Id), upload);
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Test.stopTest();

            Assert.areEqual(ana.Id, view.contactId, 'The credential is Ana\'s');
            Assert.areEqual('Pending', view.status, 'It waits for staff');
            Assert.areEqual('first-aid.pdf', view.file.fileName, 'The file should be linked');
            Assert.isTrue(queries <= 2, 'uploadCredential should stay within 2 SOQL, used ' + queries);
            Assert.isTrue(statements <= 3, 'uploadCredential should stay within 3 DML, used ' + statements);
            PW_Qualification__c saved = [
                SELECT
                    PW_Contact__c,
                    PW_Qualification_Type__c,
                    PW_Qualification_Name__c,
                    PW_Status__c,
                    PW_Issued_On__c,
                    PW_Expires_On__c,
                    PW_Proof_File_Id__c
                FROM PW_Qualification__c
                WITH SYSTEM_MODE
                LIMIT 1
            ];
            Assert.areEqual('Certification', saved.PW_Qualification_Type__c, 'Type Certification');
            Assert.areEqual('First Aid Card', saved.PW_Qualification_Name__c, 'Named First Aid Card');
            Assert.areEqual(Date.today().addMonths(-1), saved.PW_Issued_On__c, 'Issued a month ago');
            Assert.areEqual(Date.today().addMonths(23), saved.PW_Expires_On__c, 'Expires in 23 months');
            Assert.areEqual(view.file.contentVersionId, saved.PW_Proof_File_Id__c, 'Proof File ID is the file');
            Assert.areEqual(
                200 * 1024,
                [SELECT ContentSize FROM ContentVersion WHERE Id = :view.file.contentVersionId WITH SYSTEM_MODE]
                .ContentSize,
                'The whole file should be saved'
            );
            Assert.areEqual(1, new PW_TrainingCredentialsService().listCredentialsToVerify().size(), 'Staff see it');
        }
    }

    @IsTest
    static void uploadCredentialRefusesBadUploads() {
        System.runAs(coordinator()) {
            PW_Identity ana = signedIn(PW_TestDataFactory.createContacts(1)[0].Id);
            PW_CredentialUploadDto tooBig = upload('Certification', 'First Aid Card', 10);
            tooBig.file.fileBase64 = 'QUFB'.repeat(1048577);
            PW_CredentialUploadDto blankName = upload('Certification', ' ', 10);
            PW_CredentialUploadDto training = upload('Training', 'Safe Lifting', 10);
            PW_CredentialUploadDto noFile = upload('Certification', 'First Aid Card', 10);
            noFile.file = null;
            PW_CredentialUploadDto backwards = upload('Certification', 'First Aid Card', 10);
            backwards.expiresOn = backwards.issuedOn.addDays(-1);
            Refusal refusal = new Refusal();

            Assert.areEqual('PW_Error_Trn_File_Too_Big', refusal.ofUpload(ana, tooBig), 'Over 2 MB is refused');
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, refusal.ofUpload(ana, blankName), 'A name is needed');
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, refusal.ofUpload(ana, training), 'Not a Training type');
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, refusal.ofUpload(ana, noFile), 'A file is needed');
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, refusal.ofUpload(ana, backwards), 'Expiry after issue');
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, refusal.ofUpload(ana, null), 'An upload is needed');
        }
        Assert.areEqual(0, credentialCount(), 'No credential should be saved');
        Assert.areEqual(0, [SELECT COUNT() FROM ContentVersion WITH SYSTEM_MODE], 'No file should be saved');
    }

    @IsTest
    static void listMyCredentialsShowsOnlyTheSignedInVolunteersCredentials() {
        System.runAs(coordinator()) {
            List<Contact> people = PW_TestDataFactory.createContacts(2);
            PW_TrainingCredentialsService service = new PW_TrainingCredentialsService();
            service.uploadCredential(signedIn(people[0].Id), upload('Certification', 'First Aid Card', 100));
            PW_TestDataFactoryCompliance.qualification()
                .withContact(people[0].Id)
                .withStatus('Valid')
                .put('PW_Qualification_Name__c', 'Safe Lifting')
                .insertOne();
            PW_TestDataFactoryCompliance.qualification()
                .withContact(people[0].Id)
                .withStatus('Expired')
                .put('PW_Qualification_Name__c', 'CPR')
                .insertOne();
            PW_TestDataFactoryCompliance.qualification()
                .withContact(people[1].Id)
                .withStatus('Valid')
                .put('PW_Qualification_Name__c', 'Food Handler')
                .insertOne();

            Test.startTest();
            List<PW_CredentialViewDto> mine = service.listMyCredentials(signedIn(people[0].Id));
            Integer queries = Limits.getQueries();
            Test.stopTest();

            Assert.areEqual(3, mine.size(), 'Ana has 3 credentials');
            Assert.areEqual('CPR', mine[0].name, 'By name: CPR first');
            Assert.areEqual('Expired', mine[0].status, 'CPR is Expired');
            Assert.areEqual('First Aid Card', mine[1].name, 'Then First Aid Card');
            Assert.areEqual('Pending', mine[1].status, 'It waits for staff');
            Assert.isNotNull(mine[1].file, 'It has its file link');
            Assert.areEqual('Valid', mine[2].status, 'Safe Lifting is Valid');
            Assert.isTrue(queries <= 2, 'listMyCredentials should stay within 2 SOQL, used ' + queries);
        }
    }

    @IsTest
    static void portalOperationsRefuseAMissingOrKioskIdentity() {
        System.runAs(coordinator()) {
            Contact ana = PW_TestDataFactory.createContacts(1)[0];
            Refusal refusal = new Refusal();
            PW_Identity kiosk = new PW_Identity(ana.Id, PW_Identity.MODE_KIOSK, null);
            Integer before = Limits.getQueries();
            for (PW_Identity identity : new List<PW_Identity>{ null, kiosk }) {
                Assert.areEqual(PW_Exception.LABEL_NOT_AUTHORIZED, refusal.ofList(identity), 'List is refused');
                Assert.areEqual(
                    PW_Exception.LABEL_NOT_AUTHORIZED,
                    refusal.ofUpload(identity, upload('Certification', 'Card', 10)),
                    'Upload is refused'
                );
            }
            Assert.areEqual(before, Limits.getQueries(), 'No query should run before the identity check');
        }
        Assert.areEqual(0, credentialCount(), 'No credential should be saved');
    }

    // expireCredentials ---------------------------------------------------------------------------

    @IsTest
    static void expireCredentialsExpiresLapsedOnesAndRemindsAhead() {
        MessagingDouble messaging = useMessagingDouble();
        List<Contact> people = PW_TestDataFactory.createContacts(4);
        Map<String, Id> idOf = new Map<String, Id>();
        Map<String, Date> expiry = new Map<String, Date>{
            'Ana' => Date.today().addDays(-1),
            'Ben' => Date.today().addDays(PW_TrainingCredentialsSystem.reminderDays()),
            'Cara' => Date.today().addMonths(6)
        };
        Id enrollmentId;
        System.runAs(coordinator()) {
            Integer index = 0;
            for (String name : expiry.keySet()) {
                idOf.put(
                    name,
                    PW_TestDataFactoryCompliance.qualification()
                        .withContact(people[index++].Id)
                        .withStatus('Valid')
                        .withExpiresOn(expiry.get(name))
                        .insertOne()
                        .Id
                );
            }
            idOf.put(
                'Dev',
                PW_TestDataFactoryCompliance.qualification()
                    .withContact(people[3].Id)
                    .withStatus('Failed')
                    .withExpiresOn(Date.today().addMonths(-2))
                    .insertOne()
                    .Id
            );
            enrollmentId = PW_TestDataFactoryTraining.courseEnrollment()
                .withContact(people[0].Id)
                .withCourse(PW_TestDataFactoryTraining.course().insertOne().Id)
                .withStatus('Passed')
                .put('PW_Expires_On__c', Date.today().addDays(-1))
                .insertOne()
                .Id;
        }

        Test.startTest();
        Integer expired = new PW_TrainingCredentialsService().expireCredentials(Date.today());
        Test.stopTest();

        Assert.areEqual(2, expired, 'Ana\'s card and her enrollment expire');
        Assert.areEqual('Expired', reload(idOf.get('Ana')).PW_Status__c, 'Ana\'s card is Expired');
        Assert.areEqual(
            'Expired',
            [SELECT PW_Status__c FROM PW_Course_Enrollment__c WHERE Id = :enrollmentId WITH SYSTEM_MODE].PW_Status__c,
            'Ana\'s enrollment is Expired'
        );
        Assert.areEqual('Valid', reload(idOf.get('Ben')).PW_Status__c, 'Ben\'s card is still Valid');
        Assert.areEqual('Valid', reload(idOf.get('Cara')).PW_Status__c, 'Cara\'s card is still Valid');
        Assert.areEqual('Failed', reload(idOf.get('Dev')).PW_Status__c, 'Dev\'s card is still Failed');
        Assert.areEqual(2, messaging.sent.size(), 'Two emails: Ana and Ben');
        Map<Id, String> templateOf = new Map<Id, String>();
        for (PW_TemplatedSendDto send : messaging.sent) {
            templateOf.put(send.contactId, send.templateKey);
        }
        Assert.areEqual('PW_Proof_Expired', templateOf.get(people[0].Id), 'Ana is told it expired');
        Assert.areEqual('PW_Proof_Expiring', templateOf.get(people[1].Id), 'Ben is told it expires soon');
    }
}
