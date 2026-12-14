/**
 * Tests for PW_ProviderSlotsStipendsSystem: claims priced and saved for a person with no object
 * access, mileage priced by the claimant's own assignment and refused with no rule in effect, and Payouts saved with the fields only
 * Portwood sets. Payout results are covered through the service tests.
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
                PW_ProviderSlotsStipendsSystem.claimAmount(claim('Mileage', null, 10), null),
                'Newest rate'
            );
            Assert.areEqual(
                7,
                PW_ProviderSlotsStipendsSystem.claimAmount(claim('Meals', 7, null), null),
                'Amount as given'
            );
        }
    }

    private static PW_Stipend_Rule__c mileRule(Decimal rate, Id programId, Id roleId) {
        return PW_TestDataFactoryProviderSlots.stipendRule()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        PW_Stipend_Rule__c.PW_Rate_Type__c => 'Per Mile',
                        PW_Stipend_Rule__c.PW_Rate__c => rate,
                        PW_Stipend_Rule__c.PW_Program__c => programId,
                        PW_Stipend_Rule__c.PW_Role__c => roleId
                    }
                }
            )[0];
    }

    @IsTest
    static void mileageForAnAssignmentUsesItsProgramsRule() {
        Contact ava = PW_TestDataFactory.createContacts(1)[0];
        PW_Assignment__c own = PW_TestDataFactoryScheduling.assignment().withContact(ava.Id).insertOne();
        PW_Assignment__c shift = [
            SELECT PW_Shift__r.PW_Role__c, PW_Shift__r.PW_Role__r.PW_Program__c
            FROM PW_Assignment__c
            WHERE Id = :own.Id
            WITH SYSTEM_MODE
        ];
        mileRule(0.40, null, null);
        mileRule(0.70, shift.PW_Shift__r.PW_Role__r.PW_Program__c, null);
        mileRule(5, PW_TestDataFactoryPrograms.program().insertOne().Id, null);
        PW_ExpenseClaimInputDto input = claim('Mileage', null, 10);
        input.assignmentId = own.Id;
        Decimal byProgram;
        Decimal byRole;
        System.runAs(nobody()) {
            byProgram = PW_ProviderSlotsStipendsSystem.claimAmount(input, ava.Id);
        }
        mileRule(0.90, shift.PW_Shift__r.PW_Role__r.PW_Program__c, shift.PW_Shift__r.PW_Role__c);
        System.runAs(nobody()) {
            byRole = PW_ProviderSlotsStipendsSystem.claimAmount(input, ava.Id);
        }
        Assert.areEqual(7.00, byProgram, 'The program rule beats the org rule; another program is ignored');
        Assert.areEqual(9.00, byRole, 'A rule for the role beats the program rule');
    }

    @IsTest
    static void anAssignmentThatIsNotTheClaimantsOwnIsRefused() {
        List<Contact> people = PW_TestDataFactory.createContacts(2);
        PW_Assignment__c bens = PW_TestDataFactoryScheduling.assignment().withContact(people[1].Id).insertOne();
        List<Id> tries = new List<Id>{ bens.Id, people[0].Id };
        List<String> refusals = new List<String>();
        System.runAs(nobody()) {
            for (Id tried : tries) {
                PW_ExpenseClaimInputDto input = claim('Meals', 7, null);
                input.assignmentId = tried;
                try {
                    PW_ProviderSlotsStipendsSystem.claimAmount(input, people[0].Id);
                } catch (PW_Exception error) {
                    refusals.add(error.getLabelKey());
                }
            }
        }
        Assert.areEqual(
            new List<String>{ 'PW_Error_Not_Found', 'PW_Error_Not_Found' },
            refusals,
            'Someone else\'s assignment, and an Id that is not an assignment'
        );
    }

    @IsTest
    static void mileageIsAlwaysPricedByPortwoodByTheRuleInEffectOnItsDate() {
        PW_TestDataFactoryProviderSlots.stipendRule()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        PW_Stipend_Rule__c.PW_Rate_Type__c => 'Per Mile',
                        PW_Stipend_Rule__c.PW_Rate__c => 0.50,
                        PW_Stipend_Rule__c.PW_Effective_From__c => Date.today().addDays(-10)
                    }
                }
            );
        PW_ExpenseClaimInputDto tooEarly = claim('Mileage', 25, 10);
        tooEarly.claimDate = Date.today().addDays(-20);
        Decimal priced;
        String refusal;
        System.runAs(nobody()) {
            priced = PW_ProviderSlotsStipendsSystem.claimAmount(claim('Mileage', 5000, 1), null);
            try {
                PW_ProviderSlotsStipendsSystem.claimAmount(tooEarly, null);
            } catch (PW_Exception error) {
                refusal = error.getLabelKey();
            }
        }
        Assert.areEqual(0.50, priced, 'Miles times the rule; the amount sent is ignored');
        Assert.areEqual('PW_Error_Prv_No_Mileage_Rule', refusal, 'No rule was in effect on the claim date');
    }

    @IsTest
    static void mileageWithNoRuleInEffectIsRefused() {
        String refusal;
        System.runAs(nobody()) {
            try {
                PW_ProviderSlotsStipendsSystem.claimAmount(claim('Mileage', 25, 10), null);
            } catch (PW_Exception error) {
                refusal = error.getLabelKey();
            }
        }
        Assert.areEqual(
            'PW_Error_Prv_No_Mileage_Rule',
            refusal,
            'No rule in effect: refused, the amount sent is not kept'
        );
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
                null,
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
            PW_ProviderSlotsStipendsSystem.payOut(new List<PW_Payout__c>(), 'Manual');
            PW_ProviderSlotsStipendsSystem.payOut(
                new List<PW_Payout__c>{
                    new PW_Payout__c(
                        PW_Payout_Batch__c = batch.Id,
                        PW_Contact__c = ava.Id,
                        PW_Amount__c = 10,
                        PW_Over_Year_Limit__c = true
                    )
                },
                'Manual'
            );
        }
        PW_Payout__c saved = [SELECT PW_Request_Id__c, PW_Over_Year_Limit__c FROM PW_Payout__c WITH SYSTEM_MODE];
        Assert.areEqual(32, saved.PW_Request_Id__c?.length(), 'A fresh Correlation ID saved as Request ID');
        Assert.isTrue(saved.PW_Over_Year_Limit__c, 'Flag saved');
    }
}
