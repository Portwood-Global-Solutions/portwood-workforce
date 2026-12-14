/**
 * Tests for the PW_ExpenseClaimGuard trigger: a coordinator's or admin's direct change to a claim's
 * Status, Person, or Date, or a claim saved by hand as Approved, is refused with
 * PW_Error_Prv_Portwood_Only; a claim saved by hand starts Submitted; decideExpenseClaims, which
 * turns the guard on, still approves; and the guard reads nothing for 200 claims.
 */
@IsTest(testFor='ApexTrigger:PW_ExpenseClaimGuard, ApexClass:PW_ProviderSlotsStipendsSystem')
private class PW_ExpenseClaimGuardTest {
    private static User coordinator() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
    }

    private static User admin() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Admin' });
    }

    private static String portwoodOnly() {
        return PW_Exception.labelText(PW_ProviderSlotsGuard.LABEL_PORTWOOD_ONLY);
    }

    private static List<PW_Expense_Claim__c> submitted(Integer count, User owner) {
        List<PW_Expense_Claim__c> saved;
        System.runAs(owner) {
            saved = PW_TestDataFactoryProviderSlots.expenseClaim().insertMany(count);
        }
        return saved;
    }

    private static List<String> errorsOf(List<Database.SaveResult> results) {
        List<String> errors = new List<String>();
        for (Database.SaveResult result : results) {
            errors.add(result.isSuccess() ? null : result.getErrors()[0].getMessage());
        }
        return errors;
    }

    // Saves Status Approved, a new Person, and a new Date straight to three claims as the user.
    private static List<String> directChangesBy(User person, List<PW_Expense_Claim__c> claims, Id otherContact) {
        List<String> errors;
        System.runAs(person) {
            errors = errorsOf(
                Database.update(
                    new List<PW_Expense_Claim__c>{
                        new PW_Expense_Claim__c(Id = claims[0].Id, PW_Status__c = 'Approved'),
                        new PW_Expense_Claim__c(Id = claims[1].Id, PW_Contact__c = otherContact),
                        new PW_Expense_Claim__c(Id = claims[2].Id, PW_Spent_On__c = Date.today().addDays(-5))
                    },
                    false,
                    AccessLevel.USER_MODE
                )
            );
        }
        return errors;
    }

    @IsTest
    static void aCoordinatorOrAdminCannotChangeStatusPersonOrDateStraightToTheRecord() {
        User casey = coordinator();
        User owner = admin();
        List<PW_Expense_Claim__c> given = submitted(3, casey);
        PW_Expense_Claim__c claim = given[0];
        Id ben;
        System.runAs(casey) {
            ben = PW_TestDataFactory.createContacts(1)[0].Id;
        }
        Test.startTest();
        List<String> errors = directChangesBy(casey, given, ben);
        errors.addAll(directChangesBy(owner, given, ben));
        Test.stopTest();
        String refused = portwoodOnly();
        Assert.areEqual(
            new List<String>{ refused, refused, refused, refused, refused, refused },
            errors,
            'Every change refused, three each'
        );
        PW_Expense_Claim__c saved = [
            SELECT PW_Status__c
            FROM PW_Expense_Claim__c
            WHERE Id = :claim.Id
            WITH SYSTEM_MODE
        ];
        Assert.areEqual('Submitted', saved.PW_Status__c, 'Status unchanged');
        Assert.areEqual(
            0,
            [
                SELECT COUNT()
                FROM PW_Expense_Claim__c
                WHERE Id IN :given AND (PW_Contact__c = :ben OR PW_Spent_On__c = :Date.today().addDays(-5))
                WITH SYSTEM_MODE
            ],
            'Person and Date unchanged'
        );
    }

    @IsTest
    static void aClaimSavedByHandAsApprovedIsRefused() {
        String refusal;
        System.runAs(coordinator()) {
            Test.startTest();
            try {
                // As a person would save it by hand: the factory leaves the guard off for this insert (A40).
                PW_TestDataFactoryProviderSlots.expenseClaim()
                    .unguarded()
                    .insertRows(
                        new List<Map<SObjectField, Object>>{
                            new Map<SObjectField, Object>{ PW_Expense_Claim__c.PW_Status__c => 'Approved' }
                        }
                    );
            } catch (DmlException error) {
                refusal = error.getDmlMessage(0);
            }
            Test.stopTest();
        }
        Assert.areEqual(portwoodOnly(), refusal, 'A hand-made claim must start Submitted');
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Expense_Claim__c WITH SYSTEM_MODE], 'Nothing saved');
    }

    @IsTest
    static void decideExpenseClaimsStillApproves() {
        PW_ServiceRegistry.setOverride('PW_MessagingSendsService', new Mailbox());
        User casey = coordinator();
        PW_Expense_Claim__c claim = submitted(1, casey)[0];
        PW_RecordResultDto outcome;
        System.runAs(casey) {
            Test.startTest();
            outcome = PW_ProviderSlotsServices.stipends()
                .decideExpenseClaims(new List<Id>{ claim.Id }, 'Approved', 'Receipts checked')[0];
            Test.stopTest();
        }
        Assert.isTrue(outcome.success, 'Approved through Portwood code');
        PW_Expense_Claim__c saved = [
            SELECT PW_Status__c, PW_Approved_By__c
            FROM PW_Expense_Claim__c
            WHERE Id = :claim.Id
            WITH SYSTEM_MODE
        ];
        Assert.areEqual('Approved', saved.PW_Status__c, 'Approved');
        Assert.areEqual(casey.Id, saved.PW_Approved_By__c, 'Approved By set by Portwood');
        Assert.isFalse(PW_ProviderSlotsGuard.isOn(), 'The guard is off again');
    }

    @IsTest
    static void theGuardChecks200ClaimsWithNoQueryAndNoSettingSwitchesItOff() {
        User owner = new User(Id = UserInfo.getUserId());
        List<PW_Expense_Claim__c> changes = new List<PW_Expense_Claim__c>();
        for (PW_Expense_Claim__c claim : submitted(200, owner)) {
            changes.add(new PW_Expense_Claim__c(Id = claim.Id, PW_Status__c = 'Paid'));
        }
        PW_TestDataFactory.createTriggerSetting(
            new Map<SObjectField, Object>{ PW_Trigger_Setting__c.PW_Skip_All__c => true }
        );
        PW_TriggerHandler.bypass('PW_ExpenseClaimGuard');
        Integer queries;
        List<String> errors;
        System.runAs(owner) {
            Test.startTest();
            Integer before = Limits.getQueries();
            errors = errorsOf(Database.update(changes, false, AccessLevel.SYSTEM_MODE));
            queries = Limits.getQueries() - before;
            Test.stopTest();
        }
        Assert.areEqual(0, queries, 'The guard reads nothing');
        Assert.areEqual(200, errors.size(), 'One result per claim');
        Assert.areEqual(
            new Set<String>{ portwoodOnly() },
            new Set<String>(errors),
            'Skip All and a bypass do not help'
        );
    }

    /** Messaging, faked: the approval email is not under test here. */
    private class Mailbox implements PW_IMessagingSendsService {
        /**
         * Takes the emails and sends nothing.
         * @param sends the emails
         * @return an empty list
         */
        public List<PW_RecordResultDto> sendTemplated(List<PW_TemplatedSendDto> sends) {
            return new List<PW_RecordResultDto>();
        }

        /**
         * Not used here.
         * @param asOf the time
         * @return nothing
         */
        public Integer releaseHeldSends(Datetime asOf) {
            return null;
        }
    }
}
