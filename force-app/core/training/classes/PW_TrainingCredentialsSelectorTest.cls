/**
 * Tests for PW_TrainingCredentialsSelector (TRN-002): the staff queries run in user mode, so a user
 * without Portwood access reads nothing.
 */
@IsTest(testFor='ApexClass:PW_TrainingCredentialsSelector')
private class PW_TrainingCredentialsSelectorTest {
    @IsTest
    static void selectsPendingCredentialsAndTheirFilesForACoordinator() {
        System.runAs(PW_TestDataFactory.user().withPermissionSetGroup('PW_Coordinator').insertOne()) {
            Contact ana = PW_TestDataFactory.createContacts(1)[0];
            PW_CredentialUploadDto upload = new PW_CredentialUploadDto();
            upload.credentialType = 'Certification';
            upload.name = 'First Aid Card';
            upload.issuedOn = Date.today();
            upload.file = new PW_FileInputDto();
            upload.file.fileName = 'card.pdf';
            upload.file.fileBase64 = EncodingUtil.base64Encode(Blob.valueOf('card'));
            PW_CredentialViewDto uploaded = new PW_TrainingCredentialsService()
                .uploadCredential(new PW_Identity(ana.Id, PW_Identity.MODE_MAGIC_LINK, null), upload);
            PW_TestDataFactoryCompliance.qualification().withContact(ana.Id).withStatus('Valid').insertOne();
            PW_TrainingCredentialsSelector selector = new PW_TrainingCredentialsSelector();

            Test.startTest();
            List<PW_Qualification__c> pending = selector.selectPending();
            List<PW_Qualification__c> forDecision = selector.selectForDecision(new Set<Id>{ uploaded.credentialId });
            Map<Id, ContentVersion> files = selector.selectFiles(new Set<Id>{ uploaded.file.contentVersionId });
            Test.stopTest();

            Assert.areEqual(1, pending.size(), 'Only the Pending credential');
            Assert.isNotNull(pending[0].PW_Contact__r.Name, 'With the person\'s name');
            Assert.isTrue(forDecision[0].UserRecordAccess.HasEditAccess, 'The coordinator owns it');
            Assert.areEqual('card', files.get(uploaded.file.contentVersionId).Title, 'The proof file is found');
        }
    }

    @IsTest
    static void aUserWithoutPortwoodAccessReadsNothing() {
        PW_Qualification__c credential = PW_TestDataFactoryCompliance.qualification().withStatus('Pending').insertOne();
        System.runAs(PW_TestDataFactory.user().insertOne()) {
            try {
                new PW_TrainingCredentialsSelector().selectForDecision(new Set<Id>{ credential.Id });
                Assert.fail('A user without access should not read credentials');
            } catch (QueryException error) {
                Assert.isNotNull(error.getMessage(), 'User mode should refuse the query');
            }
        }
    }
}
