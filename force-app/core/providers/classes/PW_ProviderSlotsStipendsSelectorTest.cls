/**
 * Tests for PW_ProviderSlotsStipendsSelector: a coordinator reads claims, payouts, and batches
 * every way the service asks, and a safety officer, who has no Expense Claim access, reads
 * nothing.
 */
@IsTest(testFor='ApexClass:PW_ProviderSlotsStipendsSelector')
private class PW_ProviderSlotsStipendsSelectorTest {
    @IsTest
    static void aCoordinatorReadsEveryWay() {
        Contact ava = PW_TestDataFactory.createContacts(1)[0];
        Date day = Date.today().addDays(-2);
        PW_Expense_Claim__c claim = PW_TestDataFactoryProviderSlots.expenseClaim()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        PW_Expense_Claim__c.PW_Contact__c => ava.Id,
                        PW_Expense_Claim__c.PW_Status__c => 'Approved',
                        PW_Expense_Claim__c.PW_Amount__c => 12,
                        PW_Expense_Claim__c.PW_Spent_On__c => day
                    }
                }
            )[0];
        PW_Payout_Batch__c batch = PW_TestDataFactoryProviderSlots.payoutBatch()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        PW_Payout_Batch__c.PW_Period_Start__c => day,
                        PW_Payout_Batch__c.PW_Period_End__c => day
                    }
                }
            )[0];
        PW_TestDataFactoryProviderSlots.payout()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        PW_Payout__c.PW_Payout_Batch__c => batch.Id,
                        PW_Payout__c.PW_Contact__c => ava.Id,
                        PW_Payout__c.PW_Amount__c => 25,
                        PW_Payout__c.PW_Request_Id__c => 'selector-key'
                    }
                }
            );
        PW_ProviderSlotsStipendsSelector selector = new PW_ProviderSlotsStipendsSelector();
        System.runAs(PW_TestDataFactory.createUser('System Administrator', new List<String>{ 'PW_Coordinator' })) {
            Assert.areEqual(1, selector.selectClaimsByStatuses(new Set<String>{ 'Approved' }).size(), 'By status');
            Assert.areEqual(1, selector.selectClaimsByIds(new Set<Id>{ claim.Id }).size(), 'By Id');
            Assert.areEqual(1, selector.selectApprovedClaims(day, day).size(), 'Approved in the period');
            Assert.areEqual(
                25,
                selector.selectYearToDate(new Set<Id>{ ava.Id }, day.year()).get(ava.Id),
                'Paid this year'
            );
            Assert.areEqual(
                25,
                selector.selectYearToDateForClaims(new Set<Id>{ claim.Id }, day.year()).get(ava.Id),
                'Paid this year, by claim'
            );
            Assert.areEqual(1, selector.selectBatchWithPayouts(batch.Id)[0].PW_Payouts__r.size(), 'With payouts');
            Assert.areEqual(
                batch.Id,
                selector.selectPayoutsByRequestIds(new Set<String>{ 'selector-key' })[0].PW_Payout_Batch__c,
                'By Request ID'
            );
            Assert.areEqual(1, selector.selectPayoutStatuses(new Set<Id>{ batch.Id }).size(), 'Statuses');
        }
    }

    @IsTest
    static void aSafetyOfficerReadsNoClaims() {
        PW_TestDataFactoryProviderSlots.expenseClaim().insertOne();
        Boolean refused = false;
        System.runAs(PW_TestDataFactory.createUser(
            'Minimum Access - Salesforce',
            new List<String>{ 'PW_Safety_Officer' }
        )) {
            try {
                new PW_ProviderSlotsStipendsSelector().selectClaimsByStatuses(new Set<String>{ 'Submitted' });
            } catch (QueryException error) {
                refused = true;
            }
        }
        Assert.isTrue(refused, 'User mode keeps claims from a safety officer');
    }
}
