/**
 * Tests for PW_ProviderSlotsChecksSelector: each query returns what a safety officer may see, and
 * a coordinator, who has no Background Check access, reads nothing.
 */
@IsTest(testFor='ApexClass:PW_ProviderSlotsChecksSelector')
private class PW_ProviderSlotsChecksSelectorTest {
    // Checks in a later status are saved as Portwood code saves them: with PW_ProviderSlotsGuard on.
    private static List<PW_Background_Check__c> givenChecks() {
        PW_ProviderSlotsGuard.turnOn();
        try {
            return PW_TestDataFactoryProviderSlots.backgroundCheck()
                .insertRows(
                    new List<Map<SObjectField, Object>>{
                        new Map<SObjectField, Object>{
                            PW_Background_Check__c.PW_Status__c => 'Requested',
                            PW_Background_Check__c.PW_Request_Id__c => 'selector-key'
                        },
                        new Map<SObjectField, Object>{ PW_Background_Check__c.PW_Status__c => 'Needs Review' }
                    }
                );
        } finally {
            PW_ProviderSlotsGuard.turnOff();
        }
    }

    @IsTest
    static void aSafetyOfficerReadsChecksEveryWay() {
        User officer = PW_TestDataFactory.createUser('System Administrator', new List<String>{ 'PW_Safety_Officer' });
        List<PW_Background_Check__c> given = givenChecks();
        PW_ProviderSlotsChecksSelector selector = new PW_ProviderSlotsChecksSelector();
        System.runAs(officer) {
            Assert.areEqual(
                2,
                selector.selectByContactIds(new Set<Id>{ given[0].PW_Contact__c }).size(),
                'By person: both checks share one person'
            );
            Assert.areEqual(1, selector.selectByStatuses(new Set<String>{ 'Needs Review' }).size(), 'By status');
            Assert.areEqual(given[1].Id, selector.selectForReview(given[1].Id)[0].Id, 'One for review');
        }
    }

    @IsTest
    static void aCoordinatorReadsNoChecks() {
        User coordinator = PW_TestDataFactory.createUser(
            'Minimum Access - Salesforce',
            new List<String>{ 'PW_Coordinator' }
        );
        List<PW_Background_Check__c> given = givenChecks();
        Boolean refused = false;
        System.runAs(coordinator) {
            try {
                new PW_ProviderSlotsChecksSelector().selectForReview(given[0].Id);
            } catch (QueryException error) {
                refused = true;
            }
        }
        Assert.isTrue(refused, 'User mode keeps checks from a coordinator');
    }
}
