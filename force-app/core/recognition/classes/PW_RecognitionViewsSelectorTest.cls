/**
 * Tests for PW_RecognitionViewsSelector: user-mode reads for staff, and refusals for a user with no
 * access to recognition records.
 */
@IsTest(testFor='ApexClass:PW_RecognitionViewsSelector')
private class PW_RecognitionViewsSelectorTest {
    @IsTest
    static void aCoordinatorReadsRecognitionInUserMode() {
        User staff = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
        System.runAs(staff) {
            Contact person = PW_TestDataFactory.contact().insertOne();
            PW_TestDataFactoryRecognition.volunteerMilestone()
                .withContact(person.Id)
                .put('PW_Reached_On__c', Date.today())
                .insertMany(2);
            PW_TestDataFactoryRecognition.volunteerBadge()
                .withContact(person.Id)
                .put('PW_Earned_On__c', Date.today())
                .insertOne();
            PW_RecognitionViewsSelector selector = new PW_RecognitionViewsSelector();
            Assert.areEqual(person.Id, selector.contactById(person.Id).Id, 'The Contact');
            Assert.areEqual(2, selector.milestonesReachedBy(person.Id).size(), 'Both milestones');
            Assert.areEqual(1, selector.badgesEarnedBy(person.Id).size(), 'The badge');
            Assert.areEqual(1, selector.badgesEarnedSince(Date.today()).size(), 'The badge earned today');
            Assert.areEqual(
                2,
                selector.milestonesWithoutCertificateBetween(Date.today(), Date.today()).size(),
                'Neither has a certificate'
            );
            Assert.isFalse(selector.activeHoursMilestones().isEmpty(), 'The factory milestones count hours');
            Assert.isTrue(
                selector.certificateLinks(new List<PW_Volunteer_Milestone__c>()).isEmpty(),
                'No files asked for'
            );
            List<PW_Volunteer_Milestone__c> rows = new List<PW_Volunteer_Milestone__c>{
                new PW_Volunteer_Milestone__c(PW_Award_File_Id__c = 'not-an-id'),
                new PW_Volunteer_Milestone__c(PW_Award_File_Id__c = person.Id)
            };
            Assert.isTrue(selector.certificateLinks(rows).isEmpty(), 'Neither is a file the user may see');
        }
    }

    @IsTest
    static void aUserWithoutAccessReadsNothing() {
        Contact person = PW_TestDataFactory.contact().insertOne();
        User outsider = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(outsider) {
            try {
                new PW_RecognitionViewsSelector().milestonesReachedBy(person.Id);
                Assert.fail('User mode refuses an object the user cannot read');
            } catch (QueryException error) {
                Assert.isNotNull(error.getMessage(), 'The query is refused');
            }
        }
    }

    @IsTest
    static void aCertificateLinkNamesTheFileAndItsDownload() {
        System.runAs(PW_TestDataFactory.createUser(
            'Minimum Access - Salesforce',
            new List<String>{ 'PW_Coordinator' }
        )) {
            PW_FileLinkDto pdf = PW_RecognitionViewsSelector.linkTo(
                (ContentVersion) JSON.deserialize(
                    '{"Title": "100 Hours Certificate", "FileExtension": "pdf"}',
                    ContentVersion.class
                )
            );
            Assert.areEqual('100 Hours Certificate.pdf', pdf.fileName, 'The title and extension');
            Assert.isTrue(pdf.downloadUrl.startsWith('/sfc/servlet.shepherd/version/download/'), 'A download link');
            Assert.areEqual(
                'Notes',
                PW_RecognitionViewsSelector.linkTo(new ContentVersion(Title = 'Notes')).fileName,
                'No extension'
            );
        }
    }
}
