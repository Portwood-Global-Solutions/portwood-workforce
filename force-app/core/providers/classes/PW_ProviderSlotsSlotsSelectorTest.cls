/**
 * Tests for PW_ProviderSlotsSlotsSelector (PRV-001): the user-mode read of active adapters.
 */
@IsTest(testFor='ApexClass:PW_ProviderSlotsSlotsSelector')
private class PW_ProviderSlotsSlotsSelectorTest {
    @IsTest
    static void selectActiveAdaptersReadsOnlyActiveOnes() {
        User admin = PW_TestDataFactory.user().withPermissionSetGroup('PW_Admin').insertOne();
        Integer expected = 0;
        for (PW_Provider_Adapter__mdt row : PW_Provider_Adapter__mdt.getAll().values()) {
            expected += row.PW_Active__c ? 1 : 0;
        }
        System.runAs(admin) {
            Test.startTest();
            List<PW_Provider_Adapter__mdt> adapters = new PW_ProviderSlotsSlotsSelector().selectActiveAdapters();
            Test.stopTest();
            Assert.areEqual(expected, adapters.size(), 'Every active adapter should be read');
        }
    }
}
