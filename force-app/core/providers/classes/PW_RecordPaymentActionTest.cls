/**
 * Tests for PW_RecordPaymentAction: a Flow's payment results reach the Payments part 200 at a
 * time, one outcome per result, only for a holder of the PW_Provider_Intake custom permission, and
 * a refused batch answers every result with the reason.
 */
@IsTest(testFor='ApexClass:PW_RecordPaymentAction')
private class PW_RecordPaymentActionTest {
    private static final List<Integer> CALLS = new List<Integer>();
    private static String refuseWith;

    private static PW_RecordPaymentAction.Request paid(String key) {
        PW_RecordPaymentAction.Request request = new PW_RecordPaymentAction.Request();
        request.requestKey = key;
        request.status = 'Paid';
        request.amount = 25;
        request.providerReference = 'DEMO-' + key;
        return request;
    }

    private static User admin() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Admin' });
    }

    @IsTest
    static void storesAPaymentThroughTheService() {
        PW_ServiceRegistry.setOverride('PW_MessagingSendsService', new QuietMessaging());
        PW_Payment__c payment = PW_TestDataFactoryProviderSlots.payment()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        PW_Payment__c.PW_Status__c => 'Pending',
                        PW_Payment__c.PW_Request_Id__c => 'action-key'
                    }
                }
            )[0];
        PW_RecordPaymentAction.Request request = paid('action-key');
        request.registrationId = payment.PW_Registration__c;
        List<PW_RecordPaymentAction.Result> outcomes;
        System.runAs(admin()) {
            outcomes = PW_RecordPaymentAction.record(new List<PW_RecordPaymentAction.Request>{ request });
        }
        Assert.isTrue(outcomes[0].success, 'Stored');
        Assert.areEqual(payment.Id, outcomes[0].recordId, 'On the Payment');
        Assert.isNull(outcomes[0].errorKey, 'No error');
    }

    @IsTest
    static void splitsLargeFlowBatches() {
        PW_ServiceRegistry.setOverride('PW_ProviderSlotsPaymentsService', new CountingPayments());
        List<PW_RecordPaymentAction.Request> requests = new List<PW_RecordPaymentAction.Request>();
        for (Integer i = 0; i < 401; i++) {
            requests.add(paid('k' + i));
        }
        List<PW_RecordPaymentAction.Result> outcomes;
        System.runAs(admin()) {
            outcomes = PW_RecordPaymentAction.record(requests);
        }
        Assert.areEqual(new List<Integer>{ 200, 200, 1 }, CALLS, 'Three calls');
        Assert.areEqual(401, outcomes.size(), 'One outcome each');
        Assert.isTrue(outcomes[400].success, 'The last one answered');
    }

    @IsTest
    static void aRefusedBatchGivesEveryRowTheReason() {
        refuseWith = 'PW_Error_Too_Many';
        PW_ServiceRegistry.setOverride('PW_ProviderSlotsPaymentsService', new CountingPayments());
        List<PW_RecordPaymentAction.Result> outcomes;
        System.runAs(admin()) {
            outcomes = PW_RecordPaymentAction.record(
                new List<PW_RecordPaymentAction.Request>{ paid('a'), paid('b'), paid('c') }
            );
        }
        Assert.areEqual(3, outcomes.size(), 'All three answered');
        for (PW_RecordPaymentAction.Result outcome : outcomes) {
            Assert.isFalse(outcome.success, 'Refused');
            Assert.areEqual('PW_Error_Too_Many', outcome.errorKey, 'With the reason');
        }
    }

    @IsTest
    static void aUserWithoutTheIntakePermissionIsRefused() {
        PW_ServiceRegistry.setOverride('PW_ProviderSlotsPaymentsService', new CountingPayments());
        User coordinator = PW_TestDataFactory.createUser(
            'Minimum Access - Salesforce',
            new List<String>{ 'PW_Coordinator' }
        );
        List<PW_RecordPaymentAction.Result> outcomes;
        System.runAs(coordinator) {
            outcomes = PW_RecordPaymentAction.record(new List<PW_RecordPaymentAction.Request>{ paid('a'), paid('b') });
        }
        Assert.areEqual(2, outcomes.size(), 'Both answered');
        Assert.isFalse(outcomes[0].success || outcomes[1].success, 'Both refused');
        Assert.areEqual(PW_Exception.LABEL_NOT_AUTHORIZED, outcomes[1].errorKey, 'Not authorized');
        Assert.isTrue(CALLS.isEmpty(), 'The service was never called');
    }

    /** The Payments part, faked: counts each call, then stores everything or refuses. */
    private class CountingPayments implements PW_IProviderSlotsPaymentsService {
        /**
         * Counts the call and answers success for each result, or refuses the whole call.
         * @param results the results
         * @return one success each
         */
        public List<PW_RecordResultDto> recordPaymentResults(List<PW_PaymentResultDto> results) {
            if (refuseWith != null) {
                throw PW_Exception.validation(refuseWith, 'Refused');
            }
            CALLS.add(results.size());
            List<PW_RecordResultDto> answers = new List<PW_RecordResultDto>();
            while (answers.size() < results.size()) {
                PW_RecordResultDto answer = new PW_RecordResultDto();
                answer.success = true;
                answers.add(answer);
            }
            return answers;
        }

        /**
         * Not used by the action.
         * @param registrationIds the registrations
         * @return nothing
         */
        public List<PW_ProviderRequestResultDto> requestCheckout(List<Id> registrationIds) {
            throw new PW_Exception('Not used');
        }
    }

    /** Messaging, faked: takes the receipt and does nothing. */
    private class QuietMessaging implements PW_IMessagingSendsService {
        /**
         * Takes the emails.
         * @param sends the emails
         * @return no results
         */
        public List<PW_RecordResultDto> sendTemplated(List<PW_TemplatedSendDto> sends) {
            return new List<PW_RecordResultDto>();
        }

        /**
         * Not used by the action.
         * @param asOf the time
         * @return zero
         */
        public Integer releaseHeldSends(Datetime asOf) {
            return 0;
        }
    }
}
