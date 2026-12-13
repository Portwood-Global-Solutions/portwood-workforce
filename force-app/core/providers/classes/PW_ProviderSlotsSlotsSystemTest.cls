/**
 * Tests for PW_ProviderSlotsSlotsSystem (PRV-001): the Give link and the active Flow check.
 */
@IsTest(testFor='ApexClass:PW_ProviderSlotsSlotsSystem')
private class PW_ProviderSlotsSlotsSystemTest {
    @IsTest
    static void activeFlowsFindsOnlyActiveFlows() {
        User nobody = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(nobody) {
            Test.startTest();
            Set<String> none = PW_ProviderSlotsSlotsSystem.activeFlows(new Set<String>());
            Integer queriesForNone = Limits.getQueries();
            Set<String> missing = PW_ProviderSlotsSlotsSystem.activeFlows(new Set<String>{ 'No_Such_Portwood_Flow' });
            Test.stopTest();
            Assert.isTrue(none.isEmpty(), 'No names finds no Flows');
            Assert.areEqual(0, queriesForNone, 'No names needs no query');
            Assert.isTrue(missing.isEmpty(), 'A missing Flow is not active');
        }
    }

    @IsTest
    static void giveLinkWorksWithNoPortwoodAccess() {
        User nobody = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(nobody) {
            String link = PW_ProviderSlotsSlotsSystem.giveLink();
            Assert.isTrue(link == null || link.startsWith('http'), 'The Give link is blank or a web address');
        }
    }
}
