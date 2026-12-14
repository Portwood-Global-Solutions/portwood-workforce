/**
 * Tests for PW_IntakeApplicationsSystem: the guest, who has no object access, can read the form at
 * one address and the Contacts that may be the applicant, and an application row keeps the flags
 * only Portwood code sets.
 */
@IsTest(testFor='ApexClass:PW_IntakeApplicationsSystem')
private class PW_IntakeApplicationsSystemTest {
    @IsTest
    static void theGuestReadsTheFormAndTheMatchingContacts() {
        PW_Intake_Form__c form = PW_TestDataFactoryIntake.intakeForm().put('PW_Url_Slug__c', 'apply-here').insertOne();
        Contact ava = PW_TestDataFactory.contact()
            .put('FirstName', 'Ava')
            .put('LastName', 'Reed')
            .withEmail('ava.reed@example.org')
            .insertOne();
        PW_TestDataFactory.contact().put('LastName', 'Someone Else').withEmail('else@example.org').insertOne();
        System.runAs(PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>())) {
            Assert.areEqual(form.Id, PW_IntakeApplicationsSystem.formBySlug('apply-here').Id, 'The form');
            Assert.isNull(PW_IntakeApplicationsSystem.formBySlug('nowhere'), 'No form');
            List<Contact> found = PW_IntakeApplicationsSystem.candidatesFor(
                new Contact(FirstName = 'Ava', LastName = 'Reed', Email = 'AVA.REED@example.org')
            );
            Assert.areEqual(1, found.size(), 'Only the applicant\'s own matches');
            Assert.areEqual(ava.Id, found[0].Id, 'Ava');
        }
    }

    @IsTest
    static void anApplicationKeepsItsSystemFlags() {
        PW_Intake_Form__c form = PW_TestDataFactoryIntake.intakeForm().insertOne();
        Contact person = PW_TestDataFactory.contact().insertOne();
        PW_Application__c application = new PW_Application__c(
            PW_Contact__c = person.Id,
            PW_Intake_Form__c = form.Id,
            PW_Status__c = 'Submitted',
            PW_Matched_Existing__c = true,
            PW_Possible_Duplicate__c = true
        );
        System.runAs(PW_TestDataFactory.createUser(
            'Minimum Access - Salesforce',
            new List<String>{ 'PW_Coordinator' }
        )) {
            PW_IntakeApplicationsSystem.insertApplication(application);
        }
        PW_Application__c saved = [
            SELECT PW_Matched_Existing__c, PW_Possible_Duplicate__c
            FROM PW_Application__c
            WHERE Id = :application.Id
        ];
        Assert.isTrue(saved.PW_Matched_Existing__c && saved.PW_Possible_Duplicate__c, 'Both flags saved');
    }

    @IsTest
    static void theGuestsFileIsKeptWithTheApplication() {
        PW_Intake_Form__c form = PW_IntakeApplicationsTestData.volunteerWithUs();
        PW_ApplicationSubmissionDto sent = PW_IntakeApplicationsTestData.withResume(
            form.Id,
            'Ed Park',
            'ed@example.org'
        );
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            new PW_IntakeApplicationsService().submitApplication(sent);
        }
        PW_Application__c saved = [SELECT Id FROM PW_Application__c WITH SYSTEM_MODE LIMIT 1];
        List<PW_Application_Answer__c> fileAnswers = [
            SELECT PW_File_Id__c
            FROM PW_Application_Answer__c
            WHERE PW_Application__c = :saved.Id AND PW_File_Id__c != NULL
            WITH SYSTEM_MODE
        ];
        Assert.areEqual(1, fileAnswers.size(), 'The resume answer points at its file');
        Id documentId = fileAnswers[0].PW_File_Id__c;
        Assert.areEqual(
            1,
            [
                SELECT COUNT()
                FROM ContentDocumentLink
                WHERE ContentDocumentId = :documentId AND LinkedEntityId = :saved.Id
                WITH SYSTEM_MODE
            ],
            'The file is kept with the application'
        );
    }
}
