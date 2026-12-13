// TRN-006 catch-up for TRN-002, written apart from the code from score/contracts/training.yaml and the
// @card:TRN-002 @guest scenarios in score/acceptance/trn.feature: uploadCredential and listMyCredentials,
// called the way the portal calls them, through PW_GuestTrainingResource.
@IsTest(testFor='ApexClass:PW_TrainingCredentialsService, ApexClass:PW_TrainingCredentialsSystem')
private class PW_TrainingCredentialsPortalSpecTest {
    private static final String NOT_AUTHORIZED = 'PW_Error_Not_Authorized';
    private static final String VALIDATION = 'PW_Error_Validation';
    private static final String TOO_BIG = 'PW_Error_Trn_File_Too_Big';
    private static final Integer KB = 1024;

    private static String signIn(Id contactId, String mode) {
        return signInWith(contactId, PW_Portal_Session__c.PW_Mode__c, mode);
    }

    // Saves a session for the Contact with one field set, and answers the value the portal sends.
    private static String signInWith(Id contactId, SObjectField field, Object value) {
        String sessionValue = PW_Digest.randomUrlValue();
        Map<SObjectField, Object> row = new Map<SObjectField, Object>{
            PW_Portal_Session__c.PW_Contact__c => contactId,
            PW_Portal_Session__c.PW_Session_Digest__c => PW_Digest.sha256Hex(sessionValue),
            PW_Portal_Session__c.PW_Mode__c => PW_Identity.MODE_MAGIC_LINK
        };
        row.put(field, value);
        PW_TestDataFactory.createPortalSessions(new List<Map<SObjectField, Object>>{ row });
        return sessionValue;
    }

    // The portal runs as the site guest user: no object access, only the PW_Guest Apex classes.
    private static User visitor() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Guest' });
    }

    private static RestResponse call(String operation, Map<String, Object> body) {
        PW_RestTestSupport.prepare('/portwood/v1/training/' + operation, body);
        PW_GuestTrainingResource.handle();
        return RestContext.response;
    }

    // A file of about the given size, as the portal sends it.
    private static String fileOf(Integer bytes) {
        return EncodingUtil.base64Encode(Blob.valueOf('%PDF-'.rightPad(bytes, 'x')));
    }

    private static Map<String, Object> upload(String session, String name, Integer bytes) {
        return new Map<String, Object>{
            'session' => session,
            'upload' => new Map<String, Object>{
                'credentialType' => 'Certification',
                'name' => name,
                'issuedOn' => Date.today().addMonths(-1),
                'expiresOn' => Date.today().addMonths(23),
                'file' => new Map<String, Object>{ 'fileName' => 'first-aid.pdf', 'fileBase64' => fileOf(bytes) }
            }
        };
    }

    // A large upload built straight as the contract's input, so the test's own copies of the file
    // stay out of the heap the service is measured against.
    private static PW_CredentialUploadDto bigUpload(Integer bytes) {
        PW_CredentialUploadDto dto = new PW_CredentialUploadDto();
        dto.credentialType = 'Certification';
        dto.name = 'First Aid Card';
        dto.issuedOn = Date.today();
        dto.file = new PW_FileInputDto();
        dto.file.fileName = 'first-aid-scan.pdf';
        dto.file.fileBase64 = 'A'.repeat((bytes / 3) * 4);
        return dto;
    }

    private static Map<String, Object> answer(RestResponse response) {
        return (Map<String, Object>) JSON.deserializeUntyped(response.responseBody.toString());
    }

    private static Integer credentialsOf(Id contactId) {
        return [SELECT COUNT() FROM PW_Qualification__c WHERE PW_Contact__c = :contactId];
    }

    private static Integer files() {
        return [SELECT COUNT() FROM ContentVersion LIMIT 100];
    }

    // --- uploadCredential ---------------------------------------------------------------------------

    @IsTest
    static void theVolunteerUploadsAnOutsideCertificate() {
        Contact ana = PW_TestDataFactoryPeople.contact().insertOne();
        String session = signIn(ana.Id, PW_Identity.MODE_MAGIC_LINK);
        RestResponse response;
        System.runAs(visitor()) {
            response = call('uploadCredential', upload(session, 'First Aid Card', 200 * KB));
        }
        Assert.areEqual(200, response.statusCode, 'The upload is saved: ' + response.responseBody.toString());
        PW_Qualification__c saved = [
            SELECT
                Id,
                PW_Qualification_Type__c,
                PW_Qualification_Name__c,
                PW_Status__c,
                PW_Issued_On__c,
                PW_Expires_On__c,
                PW_Proof_File_Id__c
            FROM PW_Qualification__c
            WHERE PW_Contact__c = :ana.Id
        ];
        Assert.areEqual('Certification', saved.PW_Qualification_Type__c, 'Type');
        Assert.areEqual('First Aid Card', saved.PW_Qualification_Name__c, 'Credential Name');
        Assert.areEqual('Pending', saved.PW_Status__c, 'Pending until staff check it');
        Assert.areEqual(Date.today().addMonths(-1), saved.PW_Issued_On__c, 'Issued a month ago');
        Assert.areEqual(Date.today().addMonths(23), saved.PW_Expires_On__c, 'Expires in 23 months');
        ContentVersion proof = [SELECT Id FROM ContentVersion WHERE Id = :saved.PW_Proof_File_Id__c];
        Assert.isNotNull(proof, 'Proof File ID points to the saved file');
        Map<String, Object> view = answer(response);
        Assert.areEqual(String.valueOf(ana.Id), view.get('contactId'), 'A view for Ana');
        Assert.areEqual('Pending', view.get('status'), 'Pending');
        Assert.isNotNull(view.get('file'), 'A file link');
        Boolean listed = false;
        System.runAs(PW_TestDataFactory.createUser(
            'Minimum Access - Salesforce',
            new List<String>{ 'PW_Coordinator' }
        )) {
            for (PW_CredentialViewDto waiting : PW_TrainingServices.credentials().listCredentialsToVerify()) {
                listed = listed || (waiting.credentialId == saved.Id && waiting.file != null);
            }
        }
        Assert.isTrue(listed, 'The coordinator\'s list now has Ana\'s card, with its file');
    }

    @IsTest
    static void anUploadNearTheSizeLimitStaysInsideTheHeapBudget() {
        Contact ana = PW_TestDataFactoryPeople.contact().insertOne();
        String session = signIn(ana.Id, PW_Identity.MODE_MAGIC_LINK);
        PW_CredentialUploadDto body = bigUpload(1900 * KB);
        PW_CredentialViewDto view;
        Integer queries;
        Integer saves;
        Integer heap;
        System.runAs(visitor()) {
            PW_Identity signedIn = PW_IdentityResolver.resolve(session);
            Test.startTest();
            Integer heapBefore = Limits.getHeapSize();
            view = PW_TrainingServices.credentials().uploadCredential(signedIn, body);
            heap = Limits.getHeapSize() - heapBefore;
            queries = Limits.getQueries();
            saves = Limits.getDmlStatements();
            Test.stopTest();
        }
        Assert.areEqual('Pending', view.status, 'A 1.9 MB file is under the limit');
        Assert.isNotNull(view.file, 'It has a proof file');
        Assert.areEqual(1, credentialsOf(ana.Id), 'Ana has a Pending credential');
        Assert.isTrue(queries <= 2, 'uploadCredential should stay within 2 SOQL queries, used ' + queries);
        Assert.isTrue(saves <= 3, 'uploadCredential should stay within 3 DML statements, used ' + saves);
        Assert.isTrue(heap <= 6000 * KB, 'uploadCredential should stay within 6000 KB of heap, used ' + heap);
    }

    @IsTest
    static void uploadIsRefusedForATooBigFileOrABlankName() {
        Contact ana = PW_TestDataFactoryPeople.contact().insertOne();
        String session = signIn(ana.Id, PW_Identity.MODE_MAGIC_LINK);
        Map<String, Object> notAllowed = upload(session, 'First Aid Card', 10 * KB);
        ((Map<String, Object>) notAllowed.get('upload')).put('credentialType', 'Training');
        String tooBig;
        RestResponse blank;
        RestResponse wrongType;
        System.runAs(visitor()) {
            try {
                PW_TrainingServices.credentials()
                    .uploadCredential(PW_IdentityResolver.resolve(session), bigUpload(2560 * KB));
            } catch (PW_Exception error) {
                tooBig = error.getLabelKey();
            }
            blank = call('uploadCredential', upload(session, ' ', 200 * KB));
            wrongType = call('uploadCredential', notAllowed);
        }
        Assert.areEqual(TOO_BIG, tooBig, 'A 2.5 MB file is too big');
        Assert.areEqual(400, blank.statusCode, 'Blank name: refused with 400');
        Assert.areEqual(VALIDATION, PW_RestTestSupport.labelOf(blank), 'A credential needs a name');
        Assert.areEqual(
            VALIDATION,
            PW_RestTestSupport.labelOf(wrongType),
            'Uploads are Certification, License, or Other'
        );
        Assert.areEqual(0, credentialsOf(ana.Id), 'No credential is saved');
        Assert.areEqual(0, files(), 'No file is saved');
    }

    @IsTest
    static void aVolunteerCannotUploadACredentialForSomeoneElse() {
        List<Contact> people = PW_TestDataFactoryPeople.contact().insertMany(2);
        String session = signIn(people[0].Id, PW_Identity.MODE_MAGIC_LINK);
        Map<String, Object> body = upload(session, 'First Aid Card', 10 * KB);
        body.put('contactId', people[1].Id);
        RestResponse response;
        System.runAs(visitor()) {
            response = call('uploadCredential', body);
        }
        Assert.areEqual(400, response.statusCode, 'A body with a field the operation does not take is refused');
        Assert.areEqual(0, credentialsOf(people[1].Id), 'Ben has no credential');
        Assert.areEqual(0, credentialsOf(people[0].Id), 'Ana has no credential');
    }

    // --- listMyCredentials --------------------------------------------------------------------------

    @IsTest
    static void theSignedInVolunteersCredentialsAndTheirStatus() {
        List<Contact> people = PW_TestDataFactoryPeople.contact().insertMany(2);
        Contact ana = people[0];
        String session = signIn(ana.Id, PW_Identity.MODE_MAGIC_LINK);
        PW_TestDataFactoryCompliance.qualification()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        PW_Qualification__c.PW_Contact__c => ana.Id,
                        PW_Qualification__c.PW_Qualification_Name__c => 'Safe Lifting',
                        PW_Qualification__c.PW_Status__c => 'Valid'
                    },
                    new Map<SObjectField, Object>{
                        PW_Qualification__c.PW_Contact__c => ana.Id,
                        PW_Qualification__c.PW_Qualification_Name__c => 'CPR',
                        PW_Qualification__c.PW_Status__c => 'Expired'
                    },
                    new Map<SObjectField, Object>{
                        PW_Qualification__c.PW_Contact__c => people[1].Id,
                        PW_Qualification__c.PW_Qualification_Name__c => 'Food Handler',
                        PW_Qualification__c.PW_Status__c => 'Valid'
                    }
                }
            );
        RestResponse response;
        Integer queries;
        System.runAs(visitor()) {
            call('uploadCredential', upload(session, 'First Aid Card', 10 * KB));
            Test.startTest();
            response = call('listMyCredentials', new Map<String, Object>{ 'session' => session });
            queries = Limits.getQueries();
            Test.stopTest();
        }
        Assert.areEqual(200, response.statusCode, 'Ana gets her credentials');
        Map<String, Map<String, Object>> byName = new Map<String, Map<String, Object>>();
        for (Object item : (List<Object>) JSON.deserializeUntyped(response.responseBody.toString())) {
            Map<String, Object> view = (Map<String, Object>) item;
            byName.put((String) view.get('name'), view);
        }
        Assert.areEqual(new Set<String>{ 'Safe Lifting', 'First Aid Card', 'CPR' }, byName.keySet(), 'Only Ana\'s');
        Assert.areEqual('Valid', byName.get('Safe Lifting').get('status'), 'Safe Lifting is Valid');
        Assert.areEqual('Pending', byName.get('First Aid Card').get('status'), 'First Aid Card is Pending');
        Assert.isNotNull(byName.get('First Aid Card').get('file'), 'First Aid Card has a file link');
        Assert.areEqual('Expired', byName.get('CPR').get('status'), 'CPR is Expired');
        Assert.isTrue(queries <= 3, 'One query for the session and at most 2 for listMyCredentials, used ' + queries);
    }

    // --- sessions -----------------------------------------------------------------------------------

    @IsTest
    static void refusesAMissingExpiredRevokedForgedOrKioskSession() {
        Contact ana = PW_TestDataFactoryPeople.contact().insertOne();
        PW_TestDataFactoryCompliance.qualification()
            .put('PW_Contact__c', ana.Id)
            .put('PW_Qualification_Name__c', 'Safe Lifting')
            .put('PW_Status__c', 'Valid')
            .insertOne();
        String expired = signInWith(ana.Id, PW_Portal_Session__c.PW_Expires_At__c, Datetime.now().addMinutes(-1));
        String revoked = signInWith(ana.Id, PW_Portal_Session__c.PW_Revoked__c, true);
        String kiosk = signIn(ana.Id, PW_Identity.MODE_KIOSK);
        List<String> sessions = new List<String>{ null, '', expired, revoked, PW_Digest.randomUrlValue(), kiosk };
        User guest = visitor();
        List<RestResponse> responses = new List<RestResponse>();
        Integer queries;
        System.runAs(guest) {
            Test.startTest();
            for (String session : sessions) {
                responses.add(call('listMyCredentials', new Map<String, Object>{ 'session' => session }));
                responses.add(call('uploadCredential', upload(session, 'Card', 10 * KB)));
            }
            queries = Limits.getQueries();
            Test.stopTest();
        }
        Assert.areEqual(12, responses.size(), 'Two calls for each of six sessions');
        for (RestResponse response : responses) {
            Assert.areEqual(401, response.statusCode, 'Refused with 401');
            Assert.areEqual(NOT_AUTHORIZED, PW_RestTestSupport.labelOf(response), 'Not authorized');
        }
        Assert.isTrue(queries <= 12, 'At most the session lookup runs for each call, used ' + queries);
        Assert.areEqual(1, credentialsOf(ana.Id), 'No credential is saved');
        Assert.areEqual(0, files(), 'No file is saved');
    }
}
