/**
 * Tests for PW_RecordPayoutAction: a Flow's payout results reach the Stipends part 200 at a time,
 * one answer per result, only for a holder of the PW_Provider_Intake custom permission, and a
 * refused group answers each of its results with the reason.
 */
@IsTest(testFor='ApexClass:PW_RecordPayoutAction')
private class PW_RecordPayoutActionTest {
    private static final List<Integer> GROUP_SIZES = new List<Integer>();
    private static Boolean refuseAll = false;

    private static PW_RecordPayoutAction.Request sentResult(String key) {
        PW_RecordPayoutAction.Request request = new PW_RecordPayoutAction.Request();
        request.requestKey = key;
        request.status = 'Sent';
        request.providerReference = 'REF-' + key;
        return request;
    }

    // An admin holds the PW_Provider_Intake custom permission.
    private static User intakeUser() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Admin' });
    }

    @IsTest
    static void aResultIsStored() {
        PW_Payout__c payout = PW_TestDataFactoryProviderSlots.payout()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        PW_Payout__c.PW_Status__c => 'Pending',
                        PW_Payout__c.PW_Request_Id__c => 'flow-key'
                    }
                }
            )[0];
        PW_RecordPayoutAction.Request request = sentResult('flow-key');
        request.payoutId = payout.Id;
        List<PW_RecordPayoutAction.Result> answers;
        System.runAs(intakeUser()) {
            answers = PW_RecordPayoutAction.record(new List<PW_RecordPayoutAction.Request>{ request });
        }
        Assert.isTrue(answers[0].success, 'Stored');
        Assert.areEqual(payout.Id, answers[0].recordId, 'On the payout');
    }

    @IsTest
    static void bigFlowRunsGoInGroupsOfTwoHundred() {
        PW_ServiceRegistry.setOverride('PW_ProviderSlotsStipendsService', new GroupCounter());
        List<PW_RecordPayoutAction.Request> requests = new List<PW_RecordPayoutAction.Request>();
        while (requests.size() < 450) {
            requests.add(sentResult('g' + requests.size()));
        }
        List<PW_RecordPayoutAction.Result> answers;
        System.runAs(intakeUser()) {
            answers = PW_RecordPayoutAction.record(requests);
        }
        Assert.areEqual(new List<Integer>{ 200, 200, 50 }, GROUP_SIZES, 'Three groups');
        Assert.areEqual(450, answers.size(), 'An answer each');
    }

    @IsTest
    static void aRefusedGroupAnswersEachResult() {
        refuseAll = true;
        PW_ServiceRegistry.setOverride('PW_ProviderSlotsStipendsService', new GroupCounter());
        List<PW_RecordPayoutAction.Result> answers;
        System.runAs(intakeUser()) {
            answers = PW_RecordPayoutAction.record(
                new List<PW_RecordPayoutAction.Request>{ sentResult('x'), sentResult('y') }
            );
        }
        Assert.areEqual(2, answers.size(), 'Both answered');
        Assert.isFalse(answers[0].success, 'Refused');
        Assert.areEqual('PW_Error_Too_Many', answers[1].errorKey, 'With the reason');
    }

    @IsTest
    static void aUserWithoutTheIntakePermissionIsRefused() {
        PW_ServiceRegistry.setOverride('PW_ProviderSlotsStipendsService', new GroupCounter());
        List<PW_RecordPayoutAction.Result> answers;
        System.runAs(PW_TestDataFactory.createUser(
            'Minimum Access - Salesforce',
            new List<String>{ 'PW_Coordinator' }
        )) {
            answers = PW_RecordPayoutAction.record(
                new List<PW_RecordPayoutAction.Request>{ sentResult('x'), sentResult('y') }
            );
        }
        Assert.areEqual(2, answers.size(), 'Both answered');
        Assert.isFalse(answers[0].success || answers[1].success, 'Both refused');
        Assert.areEqual(PW_Exception.LABEL_NOT_AUTHORIZED, answers[1].errorKey, 'Not authorized');
        Assert.isTrue(GROUP_SIZES.isEmpty(), 'The service was never called');
    }

    /** The Stipends part, faked: notes each group's size and stores it, or refuses it. */
    private class GroupCounter implements PW_IProviderSlotsStipendsService {
        /**
         * Notes the group size and answers success for each result, or refuses the group.
         * @param results the results
         * @return one success each
         */
        public List<PW_RecordResultDto> recordPayoutResults(List<PW_PayoutResultDto> results) {
            if (refuseAll) {
                throw PW_Exception.validation('PW_Error_Too_Many', 'Refused');
            }
            GROUP_SIZES.add(results.size());
            List<PW_RecordResultDto> stored = new List<PW_RecordResultDto>();
            for (PW_PayoutResultDto result : results) {
                PW_RecordResultDto row = new PW_RecordResultDto();
                row.recordId = result.payoutId;
                row.success = true;
                stored.add(row);
            }
            return stored;
        }

        /**
         * Not used by the action.
         * @param identity the identity
         * @param claim the claim
         * @return nothing
         */
        public PW_ExpenseClaimViewDto submitMyExpenseClaim(PW_Identity identity, PW_ExpenseClaimInputDto claim) {
            return null;
        }

        /**
         * Not used by the action.
         * @param statuses the statuses
         * @return nothing
         */
        public List<PW_ExpenseClaimViewDto> listExpenseClaims(List<String> statuses) {
            return null;
        }

        /**
         * Not used by the action.
         * @param claimIds the claims
         * @param outcome the outcome
         * @param note the note
         * @return nothing
         */
        public List<PW_RecordResultDto> decideExpenseClaims(List<Id> claimIds, String outcome, String note) {
            return null;
        }

        /**
         * Not used by the action.
         * @param range the period
         * @return nothing
         */
        public PW_PayoutBatchViewDto buildPayoutBatch(PW_DateRangeDto range) {
            return null;
        }

        /**
         * Not used by the action.
         * @param batchId the batch
         * @param overLimit Hold or Send
         * @param note the note
         * @return nothing
         */
        public PW_PayoutBatchViewDto approvePayoutBatch(Id batchId, String overLimit, String note) {
            return null;
        }

        /**
         * Not used by the action.
         * @param batchId the batch
         * @return nothing
         */
        public PW_FileLinkDto exportPayoutCsv(Id batchId) {
            return null;
        }
    }
}
