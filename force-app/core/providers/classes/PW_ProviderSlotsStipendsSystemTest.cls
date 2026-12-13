/**
 * Tests for PW_ProviderSlotsStipendsSystem: claims priced and saved for a person with no object
 * access, and Payouts saved with the fields only Portwood sets.
 */
@IsTest(testFor='ApexClass:PW_ProviderSlotsStipendsSystem')
private class PW_ProviderSlotsStipendsSystemTest {
    private static User nobody() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
    }

    private static PW_ExpenseClaimInputDto claim(String kind, Decimal amount, Decimal miles) {
        PW_ExpenseClaimInputDto input = new PW_ExpenseClaimInputDto();
        input.kind = kind;
        input.amount = amount;
        input.miles = miles;
        input.claimDate = Date.today();
        return input;
    }

    @IsTest
    static void mileageUsesTheNewestRuleInEffect() {
        PW_TestDataFactoryProviderSlots.stipendRule()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        PW_Stipend_Rule__c.PW_Rate_Type__c => 'Per Mile',
                        PW_Stipend_Rule__c.PW_Rate__c => 0.40,
                        PW_Stipend_Rule__c.PW_Effective_From__c => Date.today().addYears(-1)
                    },
                    new Map<SObjectField, Object>{
                        PW_Stipend_Rule__c.PW_Rate_Type__c => 'Per Mile',
                        PW_Stipend_Rule__c.PW_Rate__c => 0.55,
                        PW_Stipend_Rule__c.PW_Effective_From__c => Date.today().addDays(-10)
                    },
                    new Map<SObjectField, Object>{
                        PW_Stipend_Rule__c.PW_Rate_Type__c => 'Per Mile',
                        PW_Stipend_Rule__c.PW_Rate__c => 9,
                        PW_Stipend_Rule__c.PW_Active__c => false
                    }
                }
            );
        System.runAs(nobody()) {
            Assert.areEqual(
                5.50,
                PW_ProviderSlotsStipendsSystem.claimAmount(claim('Mileage', null, 10)),
                'Newest rate'
            );
            Assert.areEqual(7, PW_ProviderSlotsStipendsSystem.claimAmount(claim('Meals', 7, null)), 'Amount as given');
        }
    }

    @IsTest
    static void mileageWithNoRuleKeepsTheAmountGiven() {
        System.runAs(nobody()) {
            Assert.isNull(PW_ProviderSlotsStipendsSystem.claimAmount(claim('Mileage', null, 10)), 'No rate, no amount');
        }
    }

    @IsTest
    static void savesAClaimWithoutAReceipt() {
        Contact ava = PW_TestDataFactory.createContacts(1)[0];
        PW_Expense_Claim__c saved;
        System.runAs(nobody()) {
            saved = PW_ProviderSlotsStipendsSystem.saveClaim(
                new PW_Expense_Claim__c(
                    PW_Contact__c = ava.Id,
                    PW_Category__c = 'Meals',
                    PW_Spent_On__c = Date.today(),
                    PW_Amount__c = 9
                ),
                null
            );
        }
        Assert.isNotNull(saved.Id, 'Saved');
        Assert.isNull(saved.PW_Receipt_File_Id__c, 'No receipt');
    }

    @IsTest
    static void savesPayoutsWithTheirRequestIds() {
        PW_Payout_Batch__c batch = PW_TestDataFactoryProviderSlots.payoutBatch().insertOne();
        Contact ava = PW_TestDataFactory.createContacts(1)[0];
        System.runAs(nobody()) {
            PW_ProviderSlotsStipendsSystem.insertPayouts(new List<PW_Payout__c>());
            PW_ProviderSlotsStipendsSystem.insertPayouts(
                new List<PW_Payout__c>{
                    new PW_Payout__c(
                        PW_Payout_Batch__c = batch.Id,
                        PW_Contact__c = ava.Id,
                        PW_Amount__c = 10,
                        PW_Request_Id__c = 'system-key',
                        PW_Over_Year_Limit__c = true
                    )
                }
            );
        }
        PW_Payout__c saved = [SELECT PW_Request_Id__c, PW_Over_Year_Limit__c FROM PW_Payout__c WITH SYSTEM_MODE];
        Assert.areEqual('system-key', saved.PW_Request_Id__c, 'Request ID saved');
        Assert.isTrue(saved.PW_Over_Year_Limit__c, 'Flag saved');
    }
}
