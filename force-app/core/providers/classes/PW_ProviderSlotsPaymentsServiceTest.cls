/**
 * Tests for PW_ProviderSlotsPaymentsService: checkout requests saved, never published, for paid
 * registrations, and payment results stored only against the Correlation ID of an open Payment, as an allowed
 * next step, by a holder of the PW_Provider_Intake custom permission. The Slots part and
 * Messaging are test doubles.
 */
@IsTest(testFor='ApexClass:PW_ProviderSlotsPaymentsService, ApexClass:PW_ProviderSlotsPaymentsSystem')
private class PW_ProviderSlotsPaymentsServiceTest {
    private static final List<PW_TemplatedSendDto> EMAILS = new List<PW_TemplatedSendDto>();
    private static Boolean paymentSlotReady = true;
    private static Boolean emailDown = false;

    private static void useDoubles() {
        PW_ServiceRegistry.setOverride('PW_ProviderSlotsSlotsService', new PaymentSlot());
        PW_ServiceRegistry.setOverride('PW_MessagingSendsService', new Outbox());
    }

    // Request ID is read-only for every permission set, so a saved checkout shows the system-mode
    // write. Admins hold the PW_Provider_Intake custom permission.
    private static User admin() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Admin' });
    }

    private static List<PW_Registration__c> registrations(Integer count, String paymentStatus) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Integer i = 0; i < count; i++) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Registration__c.PW_Amount_Due__c => 40,
                    PW_Registration__c.PW_Payment_Status__c => paymentStatus
                }
            );
        }
        return PW_TestDataFactoryEvents.registration().insertRows(rows);
    }

    // Pending Payments with Request IDs key-0, key-1, ... for each registration.
    private static List<PW_Payment__c> pendingPayments(List<PW_Registration__c> registrations) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Integer i = 0; i < registrations.size(); i++) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Payment__c.PW_Registration__c => registrations[i].Id,
                    PW_Payment__c.PW_Contact__c => registrations[i].PW_Registrant__c,
                    PW_Payment__c.PW_Amount__c => 40,
                    PW_Payment__c.PW_Status__c => 'Pending',
                    PW_Payment__c.PW_Request_Id__c => 'key-' + i
                }
            );
        }
        return PW_TestDataFactoryProviderSlots.payment().insertRows(rows);
    }

    // Where Change Data Capture is on for Outgoing Provider Requests (scratch orgs deploy
    // force-app/scratch-only), its change-event trigger also runs in tests whenever events are
    // delivered, at Test.stopTest or Test.getEventBus().deliver(), and sends what was saved. A test
    // that checks a request waits unsent holds the trigger first, so it passes with CDC on or off.
    private static void holdRequests() {
        PW_TriggerHandler.bypass('PW_Provider_Outbox__ChangeEvent');
    }

    private static List<PW_Provider_Outbox__c> savedRequests() {
        return [
            SELECT PW_Slot__c, PW_Action__c, PW_Record_Id__c, PW_Correlation_Id__c, PW_Payload_Json__c, PW_Sent_On__c
            FROM PW_Provider_Outbox__c
            WITH SYSTEM_MODE
            LIMIT 1000
        ];
    }

    private static PW_PaymentResultDto result(String key, String status) {
        PW_PaymentResultDto result = new PW_PaymentResultDto();
        result.requestKey = key;
        result.status = status;
        result.amount = 40;
        result.providerReference = 'DEMO-PAY-' + key;
        return result;
    }

    private static String refusal(List<Id> registrationIds) {
        try {
            new PW_ProviderSlotsPaymentsService().requestCheckout(registrationIds);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    private static List<PW_RecordResultDto> record(List<PW_PaymentResultDto> results) {
        return new PW_ProviderSlotsPaymentsService().recordPaymentResults(results);
    }

    @IsTest
    static void checkoutSavesAPendingPaymentAndAnOutgoingRequest() {
        holdRequests();
        useDoubles();
        PW_Registration__c registration = registrations(1, 'Pending')[0];
        List<PW_ProviderRequestResultDto> results;
        System.runAs(admin()) {
            results = new PW_ProviderSlotsPaymentsService().requestCheckout(new List<Id>{ registration.Id });
        }
        Assert.areEqual(1, results.size(), 'One entry');
        Assert.isFalse(results[0].published, 'Saved, never published');
        Assert.areEqual('Payment', results[0].slot, 'The Payment slot');
        PW_Payment__c payment = [
            SELECT PW_Registration__c, PW_Purpose__c, PW_Amount__c, PW_Status__c, PW_Request_Id__c, PW_Provider__c
            FROM PW_Payment__c
            WHERE Id = :results[0].recordId
            WITH SYSTEM_MODE
        ];
        Assert.areEqual(registration.Id, payment.PW_Registration__c, 'For the registration');
        Assert.areEqual('Registration', payment.PW_Purpose__c, 'For a registration');
        Assert.areEqual(40, payment.PW_Amount__c, 'The amount due');
        Assert.areEqual('Pending', payment.PW_Status__c, 'Waiting on the provider');
        Assert.areEqual(results[0].requestKey, payment.PW_Request_Id__c, 'The Correlation ID is the Request ID');
        Assert.areEqual('Demo', payment.PW_Provider__c, 'The slot adapter');
        List<PW_Provider_Outbox__c> requests = savedRequests();
        Assert.areEqual(1, requests.size(), 'One Outgoing Provider Request');
        Assert.areEqual('Payment', requests[0].PW_Slot__c, 'For the Payment slot');
        Assert.areEqual('Checkout', requests[0].PW_Action__c, 'A checkout');
        Assert.areEqual(String.valueOf(results[0].recordId), requests[0].PW_Record_Id__c, 'About the Payment');
        Assert.areEqual(payment.PW_Request_Id__c, requests[0].PW_Correlation_Id__c, 'Carrying its Request ID');
        Assert.isTrue(requests[0].PW_Payload_Json__c.contains('"amount":40'), 'Priced from the amount due');
        Assert.isNull(requests[0].PW_Sent_On__c, 'Left for publishProviderRequests');
    }

    @IsTest
    static void checkoutForSomeoneWithNoAccessStillSavesThePayment() {
        useDoubles();
        PW_Registration__c registration = registrations(1, 'Pending')[0];
        User nobody = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        List<PW_ProviderRequestResultDto> results;
        System.runAs(nobody) {
            results = new PW_ProviderSlotsPaymentsService().requestCheckout(new List<Id>{ registration.Id });
        }
        PW_Payment__c payment = [
            SELECT PW_Status__c, PW_Request_Id__c
            FROM PW_Payment__c
            WHERE PW_Registration__c = :registration.Id
            WITH SYSTEM_MODE
        ];
        Assert.areEqual('Pending', payment.PW_Status__c, 'The Payment is saved in system mode');
        Assert.areEqual(results[0].requestKey, payment.PW_Request_Id__c, 'With its Correlation ID');
        // Nobody needs Create on the event: the request is saved, and publishProviderRequests sends it.
        Assert.isFalse(results[0].published, 'Saved, not published');
        Assert.areEqual(1, savedRequests().size(), 'Its Outgoing Provider Request is saved too');
    }

    @IsTest
    static void checkoutHandlesTwoHundredRegistrationsWithinBudget() {
        useDoubles();
        List<Id> ids = new List<Id>(new Map<Id, PW_Registration__c>(registrations(200, 'Pending')).keySet());
        List<PW_ProviderRequestResultDto> results;
        Integer queries;
        Integer statements;
        System.runAs(admin()) {
            Test.startTest();
            results = new PW_ProviderSlotsPaymentsService().requestCheckout(ids);
            queries = Limits.getQueries();
            statements = Limits.getDmlStatements();
            Test.stopTest();
        }
        Assert.areEqual(200, results.size(), 'One entry each');
        Assert.areEqual(200, [SELECT COUNT() FROM PW_Payment__c WITH SYSTEM_MODE], 'One Payment each');
        Assert.areEqual(200, savedRequests().size(), 'One Outgoing Provider Request each');
        Assert.isTrue(queries <= 3, 'At most 3 queries: ' + queries);
        Assert.isTrue(statements <= 2, 'Payments and requests, one save each: ' + statements);
    }

    @IsTest
    static void checkoutReusesAWaitingPaymentAndSkipsFreeBookings() {
        useDoubles();
        List<PW_Registration__c> paid = registrations(1, 'Pending');
        pendingPayments(paid);
        PW_Registration__c free = registrations(1, 'Not Needed')[0];
        PW_Registration__c alreadyPaid = registrations(1, 'Paid')[0];
        List<PW_ProviderRequestResultDto> results;
        System.runAs(admin()) {
            results = new PW_ProviderSlotsPaymentsService()
                .requestCheckout(new List<Id>{ paid[0].Id, free.Id, paid[0].Id, alreadyPaid.Id });
        }
        Assert.areEqual(4, results.size(), 'One entry per item');
        Assert.isNull(results[3].requestKey, 'A paid registration gets no request');
        Assert.isTrue(savedRequests().isEmpty(), 'No Outgoing Provider Request');
        Assert.areEqual(results[0].recordId, results[2].recordId, 'A repeated Id gets the same entry');
        Assert.areEqual('key-0', results[0].requestKey, 'The checkout already waiting');
        Assert.isFalse(results[0].published, 'Not sent twice');
        Assert.isNull(results[1].requestKey, 'Nothing to pay');
        Assert.areEqual(free.Id, results[1].recordId, 'Points at the registration');
        Assert.areEqual(1, [SELECT COUNT() FROM PW_Payment__c WITH SYSTEM_MODE], 'No new Payment');
    }

    @IsTest
    static void checkoutRefusesBadCalls() {
        useDoubles();
        PW_Registration__c registration = registrations(1, 'Pending')[0];
        List<Id> tooMany = new List<Id>();
        for (Integer i = 0; i < 201; i++) {
            tooMany.add(registration.Id);
        }
        System.runAs(admin()) {
            Assert.areEqual('PW_Error_Too_Many', refusal(tooMany), 'More than 200');
            Assert.areEqual('PW_Error_Validation', refusal(null), 'No list');
            Assert.areEqual('PW_Error_Validation', refusal(new List<Id>{ UserInfo.getUserId() }), 'Not a registration');
            Assert.isNull(refusal(new List<Id>()), 'An empty list is fine');
            paymentSlotReady = false;
            Assert.areEqual('PW_Error_Prv_Slot_Not_Ready', refusal(new List<Id>{ registration.Id }), 'Slot not ready');
        }
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Payment__c WITH SYSTEM_MODE], 'No Payment saved');
    }

    @IsTest
    static void paidConfirmsAndFailedReleasesTheRegistration() {
        useDoubles();
        List<PW_Registration__c> given = registrations(2, 'Pending');
        List<PW_Payment__c> payments = pendingPayments(given);
        List<PW_RecordResultDto> outcomes;
        System.runAs(admin()) {
            outcomes = record(new List<PW_PaymentResultDto>{ result('key-0', 'Paid'), result('key-1', 'Failed') });
        }
        Assert.isTrue(outcomes[0].success && outcomes[1].success, 'Both stored');
        Assert.areEqual(payments[0].Id, outcomes[0].recordId, 'On the Payment');
        Map<Id, PW_Registration__c> after = new Map<Id, PW_Registration__c>(
            [SELECT PW_Status__c, PW_Payment_Status__c, PW_Payment_Ref__c FROM PW_Registration__c WITH SYSTEM_MODE]
        );
        Assert.areEqual('Paid', after.get(given[0].Id).PW_Payment_Status__c, 'Paid');
        Assert.areEqual('Registered', after.get(given[0].Id).PW_Status__c, 'Confirmed');
        Assert.areEqual('DEMO-PAY-key-0', after.get(given[0].Id).PW_Payment_Ref__c, 'With the reference');
        Assert.areEqual('Failed', after.get(given[1].Id).PW_Payment_Status__c, 'Failed');
        Assert.areEqual('Cancelled', after.get(given[1].Id).PW_Status__c, 'Spot let go');
        PW_Payment__c paid = [
            SELECT PW_Status__c, PW_Paid_On__c
            FROM PW_Payment__c
            WHERE Id = :payments[0].Id
            WITH SYSTEM_MODE
        ];
        Assert.areEqual('Paid', paid.PW_Status__c, 'Payment paid');
        Assert.isNotNull(paid.PW_Paid_On__c, 'Paid on now');
        Assert.areEqual(2, EMAILS.size(), 'A receipt and a failure notice');
        Assert.areEqual('PW_Payment_Received', EMAILS[0].templateKey, 'Receipt');
        Assert.areEqual(given[0].PW_Registrant__c, EMAILS[0].contactId, 'To the registrant');
        Assert.areEqual(given[0].Id, EMAILS[0].relatedRecordId, 'About the registration');
        Assert.areEqual('40.00', EMAILS[0].mergeValues.get('amount'), 'With the amount');
        Assert.areEqual('PW_Payment_Failed', EMAILS[1].templateKey, 'Failure notice');
    }

    @IsTest
    static void unknownRepeatedAndBadResultsAreRefused() {
        useDoubles();
        List<PW_Registration__c> given = registrations(3, 'Pending');
        pendingPayments(given);
        PW_PaymentResultDto wrongRegistration = result('key-1', 'Paid');
        wrongRegistration.registrationId = given[0].Id;
        PW_PaymentResultDto badReference = result('key-2', 'Paid');
        badReference.providerReference = 'x'.repeat(256);
        List<PW_RecordResultDto> outcomes;
        List<PW_PaymentResultDto> results = new List<PW_PaymentResultDto>{
            result('not-a-real-request', 'Paid'),
            result('key-0', 'Paid'),
            result('key-0', 'Paid'),
            wrongRegistration,
            result('key-1', 'Lost'),
            badReference,
            null,
            result('key-2', 'Refunded')
        };
        System.runAs(admin()) {
            outcomes = record(results);
        }
        Assert.areEqual('PW_Error_Prv_Unknown_Request', outcomes[0].errorKey, 'Unknown key');
        Assert.isTrue(outcomes[1].success, 'First result stored');
        Assert.areEqual('PW_Error_Prv_Replayed_Result', outcomes[2].errorKey, 'Same result twice');
        Assert.areEqual('PW_Error_Prv_Unknown_Request', outcomes[3].errorKey, 'Wrong registration');
        Assert.areEqual('PW_Error_Prv_Bad_Status_Change', outcomes[4].errorKey, 'Not a status');
        Assert.areEqual('PW_Error_Validation', outcomes[5].errorKey, 'Reference too long');
        Assert.areEqual('PW_Error_Prv_Unknown_Request', outcomes[6].errorKey, 'No result');
        Assert.areEqual('PW_Error_Prv_Bad_Status_Change', outcomes[7].errorKey, 'A Pending Payment cannot be refunded');
        Assert.areEqual(
            'Pending',
            [SELECT PW_Payment_Status__c FROM PW_Registration__c WHERE Id = :given[1].Id WITH SYSTEM_MODE]
            .PW_Payment_Status__c,
            'Refused results change nothing'
        );
    }

    @IsTest
    static void aPaidPaymentTakesOnlyARefund() {
        useDoubles();
        List<PW_Registration__c> given = registrations(1, 'Pending');
        pendingPayments(given);
        PW_PaymentResultDto refund = result('key-0', 'Refunded');
        refund.amount = 15;
        System.runAs(admin()) {
            record(new List<PW_PaymentResultDto>{ result('key-0', 'Paid') });
            List<PW_RecordResultDto> again = record(new List<PW_PaymentResultDto>{ result('key-0', 'Paid') });
            Assert.areEqual('PW_Error_Prv_Replayed_Result', again[0].errorKey, 'Paid twice is a replay');
            Assert.isTrue(record(new List<PW_PaymentResultDto>{ refund })[0].success, 'Refund stored');
            Assert.areEqual(
                'PW_Error_Prv_Bad_Status_Change',
                record(new List<PW_PaymentResultDto>{ result('key-0', 'Paid') })[0].errorKey,
                'A refunded Payment takes no more results'
            );
        }
        PW_Payment__c payment = [SELECT PW_Status__c, PW_Refunded_Amount__c FROM PW_Payment__c WITH SYSTEM_MODE];
        Assert.areEqual('Refunded', payment.PW_Status__c, 'Refunded');
        Assert.areEqual(15, payment.PW_Refunded_Amount__c, 'With the refunded amount');
    }

    @IsTest
    static void aPaymentResultMustMatchTheAmountDue() {
        useDoubles();
        List<PW_Registration__c> given = registrations(1, 'Pending');
        pendingPayments(given);
        System.runAs(admin()) {
            for (Decimal wrong : new List<Decimal>{ 0.01, -5, 400 }) {
                PW_PaymentResultDto paid = result('key-0', 'Paid');
                paid.amount = wrong;
                Assert.areEqual(
                    'PW_Error_Prv_Wrong_Amount',
                    record(new List<PW_PaymentResultDto>{ paid })[0].errorKey,
                    'Paid ' + wrong
                );
            }
            PW_PaymentResultDto failed = result('key-0', 'Failed');
            failed.amount = -1;
            Assert.areEqual(
                'PW_Error_Prv_Wrong_Amount',
                record(new List<PW_PaymentResultDto>{ failed })[0].errorKey,
                'Negative'
            );
        }
        PW_Payment__c untouched = [
            SELECT PW_Amount__c, PW_Status__c, PW_Paid_Amount__c
            FROM PW_Payment__c
            WITH SYSTEM_MODE
        ];
        Assert.areEqual(40, untouched.PW_Amount__c, 'Amount kept');
        Assert.areEqual('Pending', untouched.PW_Status__c, 'Still Pending');
        Assert.isNull(untouched.PW_Paid_Amount__c, 'Nothing received');
        Assert.areEqual(
            'Pending',
            [SELECT PW_Payment_Status__c FROM PW_Registration__c WHERE Id = :given[0].Id WITH SYSTEM_MODE]
            .PW_Payment_Status__c,
            'The registration is not confirmed'
        );

        PW_PaymentResultDto first = result('key-0', 'Refunded');
        first.amount = 30;
        PW_PaymentResultDto second = result('key-0', 'Refunded');
        second.amount = 20;
        PW_PaymentResultDto last = result('key-0', 'Refunded');
        last.amount = 10;
        System.runAs(admin()) {
            Assert.isTrue(record(new List<PW_PaymentResultDto>{ result('key-0', 'Paid') })[0].success, 'Paid 40.00');
            Assert.isTrue(record(new List<PW_PaymentResultDto>{ first })[0].success, 'Refunded 30.00');
            Assert.areEqual(
                'PW_Error_Prv_Wrong_Amount',
                record(new List<PW_PaymentResultDto>{ second })[0].errorKey,
                'Refunds past 40.00'
            );
            Assert.isTrue(record(new List<PW_PaymentResultDto>{ last })[0].success, 'A further refund up to 40.00');
        }
        PW_Payment__c payment = [
            SELECT PW_Amount__c, PW_Paid_Amount__c, PW_Refunded_Amount__c, PW_Status__c
            FROM PW_Payment__c
            WITH SYSTEM_MODE
        ];
        Assert.areEqual(40, payment.PW_Amount__c, 'Amount never changes');
        Assert.areEqual(40, payment.PW_Paid_Amount__c, 'Amount Received');
        Assert.areEqual(40, payment.PW_Refunded_Amount__c, 'Refunds add up');
        Assert.areEqual('Refunded', payment.PW_Status__c, 'Refunded');
    }

    @IsTest
    static void twoHundredResultsStayWithinBudget() {
        useDoubles();
        pendingPayments(registrations(200, 'Pending'));
        List<PW_PaymentResultDto> results = new List<PW_PaymentResultDto>();
        for (Integer i = 0; i < 200; i++) {
            results.add(result('key-' + i, 'Paid'));
        }
        List<PW_RecordResultDto> outcomes;
        Integer queries;
        Integer statements;
        System.runAs(admin()) {
            Test.startTest();
            outcomes = new PW_ProviderSlotsPaymentsService().recordPaymentResults(results);
            queries = Limits.getQueries();
            statements = Limits.getDmlStatements();
            Test.stopTest();
        }
        Assert.areEqual(200, outcomes.size(), 'One outcome each');
        Assert.isTrue(outcomes[199].success, 'All stored');
        Assert.isTrue(queries <= 3, 'At most 3 queries: ' + queries);
        Assert.isTrue(statements <= 3, 'At most 3 DML statements: ' + statements);
        Assert.areEqual(200, EMAILS.size(), 'A receipt each');
    }

    @IsTest
    static void storedResultsSurviveAnEmailFailureAndTooManyIsRefused() {
        useDoubles();
        emailDown = true;
        pendingPayments(registrations(1, 'Pending'));
        List<PW_PaymentResultDto> tooMany = new List<PW_PaymentResultDto>();
        for (Integer i = 0; i < 201; i++) {
            tooMany.add(result('key-' + i, 'Paid'));
        }
        String refused;
        System.runAs(admin()) {
            Assert.isTrue(record(new List<PW_PaymentResultDto>{ result('key-0', 'Paid') })[0].success, 'Stored');
            try {
                record(tooMany);
            } catch (PW_Exception error) {
                refused = error.getLabelKey();
            }
        }
        Assert.areEqual('PW_Error_Too_Many', refused, 'More than 200');
    }

    @IsTest
    static void aCoordinatorCannotStoreResults() {
        useDoubles();
        List<PW_Registration__c> given = registrations(1, 'Pending');
        pendingPayments(given);
        User coordinator = PW_TestDataFactory.createUser(
            'Minimum Access - Salesforce',
            new List<String>{ 'PW_Coordinator' }
        );
        String refused;
        System.runAs(coordinator) {
            try {
                record(new List<PW_PaymentResultDto>{ result('key-0', 'Paid') });
            } catch (PW_Exception error) {
                refused = error.getLabelKey();
            }
        }
        Assert.areEqual(PW_Exception.LABEL_NOT_AUTHORIZED, refused, 'No intake permission');
        Assert.areEqual(
            'Pending',
            [SELECT PW_Payment_Status__c FROM PW_Registration__c WHERE Id = :given[0].Id WITH SYSTEM_MODE]
            .PW_Payment_Status__c,
            'Registration unchanged'
        );
    }

    /** The Slots part, faked: the Payment slot with the Demo adapter, ready unless a test says not. */
    private class PaymentSlot implements PW_IProviderSlotsSlotsService {
        /**
         * Not used by payments.
         * @return nothing
         */
        public String getGiveLink() {
            throw new PW_Exception('Not used');
        }

        /**
         * The Payment slot, and a Donation slot that is never ready.
         * @return two statuses
         */
        public List<PW_SlotStatusDto> getSlotStatuses() {
            List<PW_SlotStatusDto> statuses = new List<PW_SlotStatusDto>();
            for (String slot : new List<String>{ 'Donation', 'Payment' }) {
                PW_SlotStatusDto status = new PW_SlotStatusDto();
                status.slot = slot;
                status.adapterKind = 'Demo';
                status.ready = slot == 'Payment' && paymentSlotReady;
                statuses.add(status);
            }
            return statuses;
        }

        /**
         * Not used by payments.
         * @param gifts the gifts
         * @return nothing
         */
        public List<PW_RecordResultDto> recordGifts(List<PW_GiftInputDto> gifts) {
            throw new PW_Exception('Not used');
        }

        /**
         * Not used by payments.
         * @param slot the slot
         * @return nothing
         */
        public PW_SlotStatusDto sendTestRequest(String slot) {
            throw new PW_Exception('Not used');
        }

        /**
         * Not used by payments.
         * @param input the answers
         * @return nothing
         */
        public PW_SlotStatusDto configureSlot(PW_SlotConfigInputDto input) {
            throw new PW_Exception('Not used');
        }
    }

    /** Messaging, faked: keeps the emails, or is down. */
    private class Outbox implements PW_IMessagingSendsService {
        /**
         * Not used by payments.
         * @param asOf the time
         * @return nothing
         */
        public Integer releaseHeldSends(Datetime asOf) {
            throw new PW_Exception('Not used');
        }

        /**
         * Keeps the emails, or fails when email is down.
         * @param sends the emails
         * @return one success each
         */
        public List<PW_RecordResultDto> sendTemplated(List<PW_TemplatedSendDto> sends) {
            if (emailDown) {
                throw new PW_Exception('Email is down');
            }
            EMAILS.addAll(sends);
            List<PW_RecordResultDto> rows = new List<PW_RecordResultDto>();
            for (PW_TemplatedSendDto send : sends) {
                PW_RecordResultDto row = new PW_RecordResultDto();
                row.success = true;
                rows.add(row);
            }
            return rows;
        }
    }
}
