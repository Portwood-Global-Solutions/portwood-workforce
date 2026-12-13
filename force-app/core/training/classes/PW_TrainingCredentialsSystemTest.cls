/**
 * Tests for PW_TrainingCredentialsSystem (TRN-002): the system-mode helpers behind the portal and
 * the nightly run.
 */
@IsTest(testFor='ApexClass:PW_TrainingCredentialsSystem')
private class PW_TrainingCredentialsSystemTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    @IsTest
    static void viewsSkipProofFileIdsThatAreNotFiles() {
        System.runAs(runner()) {
            PW_Qualification__c credential = PW_TestDataFactoryCompliance.qualification()
                .withStatus('Valid')
                .put('PW_Qualification_Type__c', 'Other')
                .put('PW_Proof_File_Id__c', 'not-a-file')
                .insertOne();
            List<PW_Qualification__c> credentials = new List<PW_Qualification__c>{ credential };

            Test.startTest();
            Set<Id> fileIds = PW_TrainingCredentialsSystem.fileIdsOf(credentials);
            List<PW_CredentialViewDto> views = PW_TrainingCredentialsSystem.views(
                credentials,
                new Map<Id, ContentVersion>()
            );
            Test.stopTest();

            Assert.isTrue(fileIds.isEmpty(), 'A value that is not a ContentVersion Id is skipped');
            Assert.isNull(views[0].file, 'No file link without a file');
            Assert.areEqual('Other', PW_TrainingCredentialsSystem.nameOf(credential), 'No name falls back to type');
        }
    }

    @IsTest
    static void saveFailuresGetPlainLabelKeys() {
        System.runAs(runner()) {
            List<PW_Qualification__c> credentials = PW_TestDataFactoryCompliance.qualification()
                .withStatus('Valid')
                .insertMany(2);
            delete as system credentials[0];
            credentials[1].PW_Status__c = null;
            List<Database.SaveResult> saved = Database.update(credentials, false, AccessLevel.SYSTEM_MODE);

            Map<Id, String> failureOf = PW_TrainingCredentialsSystem.failuresOf(saved, credentials);

            Assert.areEqual('PW_Error_Not_Found', failureOf.get(credentials[0].Id), 'A deleted record is not found');
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, failureOf.get(credentials[1].Id), 'A bad value');
            Assert.isTrue(PW_TrainingCredentialsSystem.reminderDays() >= 1, 'Reminders go at least a day ahead');
        }
    }

    @IsTest
    static void expireWithNothingDueSendsNothing() {
        System.runAs(runner()) {
            Integer queries = Limits.getQueries();
            Integer expired = PW_TrainingCredentialsSystem.expire(
                new List<PW_Qualification__c>(),
                new List<PW_Course_Enrollment__c>(),
                Date.today()
            );
            Assert.areEqual(0, expired, 'Nothing expires');
            Assert.isTrue(Limits.getQueries() - queries <= 2, 'Only the portal address is read');
        }
    }
}
