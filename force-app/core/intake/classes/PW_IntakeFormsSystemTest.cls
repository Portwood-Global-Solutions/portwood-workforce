/**
 * Tests for PW_IntakeFormsSystem: a form by its web address and the taken-address check, both
 * across sharing.
 */
@IsTest(testFor='ApexClass:PW_IntakeFormsSystem')
private class PW_IntakeFormsSystemTest {
    @IsTest
    static void findsAFormByAddressAndCountsOtherUsers() {
        PW_Intake_Form__c form = PW_TestDataFactoryIntake.intakeForm().put('PW_Url_Slug__c', 'help-us').insertOne();
        PW_TestDataFactoryIntake.formQuestion().withIntakeForm(form.Id).insertMany(2);
        User una = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(una) {
            PW_Intake_Form__c found = PW_IntakeFormsSystem.formBySlug('help-us');
            Assert.areEqual(form.Id, found.Id, 'Found without object access');
            Assert.areEqual(2, found.PW_Questions__r.size(), 'With its questions');
            Assert.isNull(PW_IntakeFormsSystem.formBySlug('nobody'), 'Unknown address');
            Assert.areEqual(1, PW_IntakeFormsSystem.countOtherFormsWithSlug('help-us', null), 'Taken for a new form');
            Assert.areEqual(
                0,
                PW_IntakeFormsSystem.countOtherFormsWithSlug('help-us', form.Id),
                'Free for the same form'
            );
        }
    }
}
