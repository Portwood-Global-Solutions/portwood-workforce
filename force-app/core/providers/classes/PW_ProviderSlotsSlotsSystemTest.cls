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

    @IsTest
    static void giveLinkComesFromAnActiveDonationAdapter() {
        User nobody = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(nobody) {
            PW_Provider_Adapter__mdt off = new PW_Provider_Adapter__mdt(
                PW_Slot__c = 'Donation',
                PW_Active__c = false,
                PW_Give_Url__c = 'https://example.org/off'
            );
            PW_Provider_Adapter__mdt payment = new PW_Provider_Adapter__mdt(
                PW_Slot__c = 'Payment',
                PW_Active__c = true,
                PW_Give_Url__c = 'https://example.org/pay'
            );
            PW_Provider_Adapter__mdt give = new PW_Provider_Adapter__mdt(
                PW_Slot__c = 'Donation',
                PW_Active__c = true,
                PW_Give_Url__c = 'https://example.org/give'
            );
            Assert.areEqual(
                'https://example.org/give',
                PW_ProviderSlotsSlotsSystem.giveLinkFrom(new List<PW_Provider_Adapter__mdt>{ off, payment, give }),
                'Only an active Donation adapter gives the link'
            );
            Assert.isNull(
                PW_ProviderSlotsSlotsSystem.giveLinkFrom(new List<PW_Provider_Adapter__mdt>{ off, payment }),
                'No active Donation adapter means no link'
            );
        }
    }

    @IsTest
    static void activeFlowsFindsAnActiveFlow() {
        List<FlowDefinitionView> flows = [
            SELECT ApiName
            FROM FlowDefinitionView
            WHERE IsActive = TRUE
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        User nobody = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(nobody) {
            Set<String> names = new Set<String>();
            for (FlowDefinitionView flow : flows) {
                names.add(flow.ApiName);
            }
            Assert.areEqual(
                names.size(),
                PW_ProviderSlotsSlotsSystem.activeFlows(names).size(),
                'Every active Flow named should be found'
            );
        }
    }
}
