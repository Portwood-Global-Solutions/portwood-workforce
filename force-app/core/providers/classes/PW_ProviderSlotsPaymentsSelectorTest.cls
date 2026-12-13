/**
 * Tests for PW_ProviderSlotsPaymentsSelector: an admin finds Payments by Request ID with the
 * registration and event they are for, and a safety officer, who has no Payment access, reads
 * nothing.
 */
@IsTest(testFor='ApexClass:PW_ProviderSlotsPaymentsSelector')
private class PW_ProviderSlotsPaymentsSelectorTest {
    private static PW_Payment__c givenPayment() {
        PW_Registration__c registration = PW_TestDataFactoryEvents.registration().insertOne();
        return PW_TestDataFactoryProviderSlots.payment()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        PW_Payment__c.PW_Registration__c => registration.Id,
                        PW_Payment__c.PW_Request_Id__c => 'selector-key'
                    }
                }
            )[0];
    }

    @IsTest
    static void anAdminFindsPaymentsByRequestId() {
        User admin = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Admin' });
        PW_Payment__c given = givenPayment();
        List<PW_Payment__c> found;
        System.runAs(admin) {
            found = new PW_ProviderSlotsPaymentsSelector()
                .selectByRequestIds(new Set<String>{ 'selector-key', 'none' });
        }
        Assert.areEqual(1, found.size(), 'Only the matching Payment');
        Assert.areEqual(given.Id, found[0].Id, 'The Payment');
        Assert.isNotNull(found[0].PW_Registration__r.PW_Registrant__c, 'With the registrant');
        Assert.isNotNull(found[0].PW_Registration__r.PW_Event__r.Name, 'With the event name');
    }

    @IsTest
    static void aSafetyOfficerReadsNoPayments() {
        User officer = PW_TestDataFactory.createUser(
            'Minimum Access - Salesforce',
            new List<String>{ 'PW_Safety_Officer' }
        );
        givenPayment();
        Boolean refused = false;
        System.runAs(officer) {
            try {
                new PW_ProviderSlotsPaymentsSelector().selectByRequestIds(new Set<String>{ 'selector-key' });
            } catch (QueryException error) {
                refused = true;
            }
        }
        Assert.isTrue(refused, 'User mode keeps Payments from a safety officer');
    }
}
