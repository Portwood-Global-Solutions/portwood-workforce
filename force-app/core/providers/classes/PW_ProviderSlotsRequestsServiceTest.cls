/**
 * Tests for PW_ProviderSlotsRequestsService and PW_ProviderSlotsRequestsSystem: each unsent request
 * goes out once as a signed event, Sent On is set, and the record it is about is marked sent only
 * when it still waits for that request; 200 mixed requests stay within the budget.
 */
@IsTest(
    testFor='ApexClass:PW_ProviderSlotsRequestsService, ApexClass:PW_ProviderSlotsRequestsSystem, ApexClass:PW_ProviderSlotsRequestsSelector, ApexClass:PW_ProviderSlotsRequestsServiceStub'
)
private class PW_ProviderSlotsRequestsServiceTest {
    private static final PW_IProviderSlotsRequestsService SERVICE = new PW_ProviderSlotsRequestsService();

    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private static List<PW_ProviderRequestOutbox.Request> requests(String slot, String action, Integer count) {
        List<PW_ProviderRequestOutbox.Request> built = new List<PW_ProviderRequestOutbox.Request>();
        for (Integer i = 0; i < count; i++) {
            built.add(PW_ProviderRequestOutbox.request(slot, action, new Map<String, Object>{ 'n' => i }));
        }
        return built;
    }

    private static List<PW_Payment__c> payments(List<PW_ProviderRequestOutbox.Request> built, String status) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (PW_ProviderRequestOutbox.Request request : built) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Payment__c.PW_Status__c => status,
                    PW_Payment__c.PW_Request_Id__c => request.correlationId,
                    PW_Payment__c.PW_Request_Sent_On__c => null
                }
            );
        }
        List<PW_Payment__c> saved = PW_TestDataFactoryProviderSlots.payment().insertRows(rows);
        link(built, saved);
        return saved;
    }

    private static List<PW_Background_Check__c> checks(List<PW_ProviderRequestOutbox.Request> built) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (PW_ProviderRequestOutbox.Request request : built) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Background_Check__c.PW_Status__c => 'Requested',
                    PW_Background_Check__c.PW_Request_Id__c => request.correlationId,
                    PW_Background_Check__c.PW_Requested_On__c => null
                }
            );
        }
        // Requested checks are saved as Portwood code saves them: with PW_ProviderSlotsGuard on.
        List<PW_Background_Check__c> saved;
        PW_ProviderSlotsGuard.turnOn();
        try {
            saved = PW_TestDataFactoryProviderSlots.backgroundCheck().insertRows(rows);
        } finally {
            PW_ProviderSlotsGuard.turnOff();
        }
        link(built, saved);
        return saved;
    }

    private static List<PW_Payout__c> payouts(List<PW_ProviderRequestOutbox.Request> built) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (PW_ProviderRequestOutbox.Request request : built) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Payout__c.PW_Status__c => 'Pending',
                    PW_Payout__c.PW_Request_Id__c => request.correlationId
                }
            );
        }
        List<PW_Payout__c> saved = PW_TestDataFactoryProviderSlots.payout().insertRows(rows);
        link(built, saved);
        return saved;
    }

    private static void link(List<PW_ProviderRequestOutbox.Request> built, List<SObject> saved) {
        for (Integer i = 0; i < built.size(); i++) {
            built[i].recordId = saved[i].Id;
        }
    }

    private static List<Id> save(List<PW_ProviderRequestOutbox.Request> built) {
        PW_ProviderRequestOutbox.save(built);
        Set<String> keys = new Set<String>();
        for (PW_ProviderRequestOutbox.Request request : built) {
            keys.add(request.correlationId);
        }
        return new List<Id>(
            new Map<Id, PW_Provider_Outbox__c>(
                    [SELECT Id FROM PW_Provider_Outbox__c WHERE PW_Correlation_Id__c IN :keys WITH SYSTEM_MODE]
                )
                .keySet()
        );
    }

    @IsTest
    static void theRegistryHandsOutTheRequestsPartAndItsStubSaysNotBuilt() {
        System.runAs(runner()) {
            Assert.isInstanceOfType(
                PW_ProviderSlotsServices.requests(),
                PW_ProviderSlotsRequestsService.class,
                'The built Requests part'
            );
            PW_ServiceRegistry.setOverride(
                'PW_ProviderSlotsRequestsService',
                new PW_ProviderSlotsRequestsServiceStub()
            );
            Integer refused = 0;
            try {
                PW_ProviderSlotsServices.requests().publishProviderRequests(new List<Id>());
            } catch (PW_Exception notBuilt) {
                refused++;
            }
            try {
                PW_ProviderSlotsServices.requests().retryProviderRequests(15);
            } catch (PW_Exception notBuilt) {
                refused++;
            }
            Assert.areEqual(2, refused, 'The stub answers each operation with the not-built-yet error');
        }
    }

    @IsTest
    static void sendsOneSignedEventPerRequestAndMarksThePaymentSent() {
        System.runAs(runner()) {
            List<PW_ProviderRequestOutbox.Request> built = requests('Payment', 'Checkout', 1);
            PW_Payment__c payment = payments(built, 'Pending')[0];
            List<Id> requestIds = save(built);

            Integer sent = SERVICE.publishProviderRequests(requestIds);

            Assert.areEqual(1, sent, 'One sent');
            List<PW_Provider_Request__e> events = PW_ProviderSlotsRequestsSystem.lastPublished;
            Assert.areEqual(1, events.size(), 'One event');
            Assert.areEqual('Payment', events[0].PW_Slot__c, 'Slot');
            Assert.areEqual('Checkout', events[0].PW_Action__c, 'Action');
            Assert.areEqual(String.valueOf(payment.Id), events[0].PW_Record_Id__c, 'Record');
            Assert.areEqual(built[0].correlationId, events[0].PW_Correlation_Id__c, 'Correlation ID');
            Assert.areEqual(built[0].adapterName, events[0].PW_Adapter_Name__c, 'Adapter');
            Assert.isTrue(PW_ProviderRequestSigner.isValid(events[0]), 'Signed');
            PW_Provider_Outbox__c request = [
                SELECT PW_Sent_On__c
                FROM PW_Provider_Outbox__c
                WHERE Id = :requestIds[0]
                WITH SYSTEM_MODE
            ];
            Assert.isNotNull(request.PW_Sent_On__c, 'Sent On set');
            payment = [
                SELECT PW_Request_Sent_On__c, PW_Status__c
                FROM PW_Payment__c
                WHERE Id = :payment.Id
                WITH SYSTEM_MODE
            ];
            Assert.isNotNull(payment.PW_Request_Sent_On__c, 'Request Sent On set');
            Assert.areEqual('Pending', payment.PW_Status__c, 'Still Pending');
        }
    }

    @IsTest
    static void aRequestAlreadySentIsNeverSentAgain() {
        System.runAs(runner()) {
            List<PW_ProviderRequestOutbox.Request> built = requests('Stipend', 'Send', 1);
            payouts(built);
            List<Id> requestIds = save(built);
            Assert.areEqual(1, SERVICE.publishProviderRequests(requestIds), 'Sent the first time');
            PW_ProviderSlotsRequestsSystem.lastPublished = new List<PW_Provider_Request__e>();
            Assert.areEqual(0, SERVICE.publishProviderRequests(requestIds), 'Nothing the second time');
            Assert.isTrue(PW_ProviderSlotsRequestsSystem.lastPublished.isEmpty(), 'No second event');
        }
    }

    @IsTest
    static void aRecordNoLongerWaitingIsNotMarked() {
        System.runAs(runner()) {
            List<PW_ProviderRequestOutbox.Request> built = requests('Payment', 'Checkout', 2);
            List<PW_Payment__c> saved = payments(built, 'Cancelled');
            // The second one's Request ID no longer matches its request.
            built[1].recordId = payments(requests('Payment', 'Checkout', 1), 'Pending')[0].Id;
            List<Id> requestIds = save(built);

            Assert.areEqual(2, SERVICE.publishProviderRequests(requestIds), 'Both requests go out');
            for (PW_Payment__c payment : [
                SELECT PW_Request_Sent_On__c, PW_Status__c
                FROM PW_Payment__c
                WHERE Id IN :new List<Id>{ saved[0].Id, built[1].recordId }
                WITH SYSTEM_MODE
            ]) {
                Assert.isNull(payment.PW_Request_Sent_On__c, 'Not marked: cancelled, or another request');
            }
        }
    }

    @IsTest
    static void aTestRequestWithNoRecordIsSent() {
        System.runAs(runner()) {
            List<Id> requestIds = save(requests('Donation', 'Test', 1));
            Assert.areEqual(1, SERVICE.publishProviderRequests(requestIds), 'Sent');
            Assert.isNull(PW_ProviderSlotsRequestsSystem.lastPublished[0].PW_Record_Id__c, 'No record');
        }
    }

    @IsTest
    static void refusesMoreThan200AndAnswersZeroForNone() {
        System.runAs(runner()) {
            List<Id> tooMany = new List<Id>();
            Id anyId = UserInfo.getUserId();
            for (Integer i = 0; i < 201; i++) {
                tooMany.add(anyId);
            }
            try {
                SERVICE.publishProviderRequests(tooMany);
                Assert.fail('Refused');
            } catch (PW_Exception error) {
                Assert.areEqual('PW_Error_Too_Many', error.getLabelKey(), 'Too many');
            }
            Assert.areEqual(0, SERVICE.publishProviderRequests(null), 'None');
            Assert.areEqual(0, SERVICE.publishProviderRequests(new List<Id>()), 'Empty');
        }
    }

    @IsTest
    static void sends200MixedRequestsWithinItsBudget() {
        System.runAs(runner()) {
            List<PW_ProviderRequestOutbox.Request> forPayments = requests('Payment', 'Checkout', 70);
            List<PW_ProviderRequestOutbox.Request> forChecks = requests('Background Check', 'Order', 65);
            List<PW_ProviderRequestOutbox.Request> forPayouts = requests('Stipend', 'Send', 65);
            payments(forPayments, 'Pending');
            checks(forChecks);
            payouts(forPayouts);
            List<PW_ProviderRequestOutbox.Request> all = new List<PW_ProviderRequestOutbox.Request>();
            all.addAll(forPayments);
            all.addAll(forChecks);
            all.addAll(forPayouts);
            List<Id> requestIds = save(all);
            PW_IdentitySystem.pepper();

            Test.startTest();
            Integer sent = SERVICE.publishProviderRequests(requestIds);
            Integer soql = Limits.getQueries();
            Integer dml = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            Test.stopTest();

            Assert.areEqual(200, sent, 'All sent');
            Assert.areEqual(200, PW_ProviderSlotsRequestsSystem.lastPublished.size(), '200 events');
            Assert.isTrue(soql <= 5, 'At most 5 SOQL: ' + soql);
            Assert.isTrue(dml <= 4, 'At most 4 DML: ' + dml);
            Assert.isTrue(cpu <= 2000, 'At most 2000 ms CPU: ' + cpu);
            Assert.areEqual(
                70,
                [SELECT COUNT() FROM PW_Payment__c WHERE PW_Request_Sent_On__c != NULL WITH SYSTEM_MODE],
                'Payments'
            );
            Assert.areEqual(
                65,
                [
                    SELECT COUNT()
                    FROM PW_Background_Check__c
                    WHERE PW_Status__c = 'Requested' AND PW_Requested_On__c != NULL
                    WITH SYSTEM_MODE
                ],
                'Checks'
            );
            Assert.areEqual(
                65,
                [SELECT COUNT() FROM PW_Payout__c WHERE PW_Status__c = 'Sent' WITH SYSTEM_MODE],
                'Payouts'
            );
            Assert.areEqual(
                0,
                [SELECT COUNT() FROM PW_Provider_Outbox__c WHERE PW_Sent_On__c = NULL WITH SYSTEM_MODE],
                'None left'
            );
        }
    }
}
