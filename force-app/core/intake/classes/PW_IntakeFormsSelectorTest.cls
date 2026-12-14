/**
 * Tests for PW_IntakeFormsSelector: forms with their questions in order, in user mode.
 */
@IsTest(testFor='ApexClass:PW_IntakeFormsSelector')
private class PW_IntakeFormsSelectorTest {
    @IsTest
    static void readsFormsWithTheirQuestionsInOrder() {
        User andy = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Admin' });
        PW_Intake_Form__c form = PW_TestDataFactoryIntake.intakeForm().insertOne();
        PW_TestDataFactoryIntake.formQuestion()
            .insertRows(
                new List<Map<Schema.SObjectField, Object>>{
                    new Map<Schema.SObjectField, Object>{
                        PW_Form_Question__c.PW_Intake_Form__c => form.Id,
                        PW_Form_Question__c.PW_Order__c => 2
                    },
                    new Map<Schema.SObjectField, Object>{
                        PW_Form_Question__c.PW_Intake_Form__c => form.Id,
                        PW_Form_Question__c.PW_Order__c => 1
                    }
                }
            );
        System.runAs(andy) {
            PW_IntakeFormsSelector selector = new PW_IntakeFormsSelector();
            PW_Intake_Form__c one = selector.selectByIdWithQuestions(form.Id);
            Assert.areEqual(1, one.PW_Questions__r[0].PW_Order__c, 'First by order');
            Assert.areEqual(1, selector.selectAllWithQuestions().size(), 'Every form');
            Assert.isNull(selector.selectByIdWithQuestions(null), 'No form');
        }
    }

    @IsTest
    static void userModeHidesFormsFromSomeoneWithoutAccess() {
        User una = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        PW_TestDataFactoryIntake.intakeForm().insertOne();
        System.runAs(una) {
            Boolean refused = false;
            try {
                new PW_IntakeFormsSelector().selectAllWithQuestions();
            } catch (QueryException error) {
                refused = true;
            }
            Assert.isTrue(refused, 'User mode refuses the query');
        }
    }
}
