/**
 * Tests for PW_SetupSettingsSelector (SET-002): the user-mode read of Portwood Settings.
 */
@IsTest(testFor='ApexClass:PW_SetupSettingsSelector')
private class PW_SetupSettingsSelectorTest {
    @IsTest
    static void selectDefaultReadsTheNamedFields() {
        User coordinator = PW_TestDataFactory.user().withPermissionSetGroup('PW_Coordinator').insertOne();
        System.runAs(coordinator) {
            Test.startTest();
            PW_Settings__mdt settings = new PW_SetupSettingsSelector()
                .selectDefault(new Set<String>{ 'PW_Identity_Mode__c', 'PW_Lapse_Days__c', 'PW_Not_A_Field__c' });
            Test.stopTest();
            PW_Settings__mdt expected = PW_Settings__mdt.getInstance(PW_SetupSettingsSelector.DEFAULT_RECORD);
            Assert.isNotNull(settings, 'A coordinator should read the Default record');
            Assert.areEqual(expected.PW_Identity_Mode__c, settings.PW_Identity_Mode__c, 'Sign-In Mode should be read');
            Assert.areEqual(expected.PW_Lapse_Days__c, settings.PW_Lapse_Days__c, 'Days Until Lapsed should be read');
        }
    }

    @IsTest
    static void selectDefaultShowsNothingWithoutAccess() {
        User nobody = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(nobody) {
            PW_Settings__mdt settings;
            try {
                settings = new PW_SetupSettingsSelector().selectDefault(new Set<String>{ 'PW_Identity_Mode__c' });
            } catch (QueryException error) {
                settings = null;
            }
            Assert.isNull(settings, 'A user with no Portwood access should read no settings');
        }
    }
}
