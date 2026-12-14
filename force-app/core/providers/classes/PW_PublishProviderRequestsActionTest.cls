/**
 * Tests for PW_PublishProviderRequestsAction: the flow's requests reach the Requests part 200 at a
 * time with one answer each, and a failed group is logged and left for the hourly job.
 */
@IsTest(testFor='ApexClass:PW_PublishProviderRequestsAction')
private class PW_PublishProviderRequestsActionTest {
    private static final List<Integer> CALLS = new List<Integer>();

    private static List<PW_PublishProviderRequestsAction.Request> requests(List<Id> ids) {
        List<PW_PublishProviderRequestsAction.Request> built = new List<PW_PublishProviderRequestsAction.Request>();
        for (Id requestId : ids) {
            PW_PublishProviderRequestsAction.Request request = new PW_PublishProviderRequestsAction.Request();
            request.requestId = requestId;
            built.add(request);
        }
        return built;
    }

    @IsTest
    static void sendsASavedRequestThroughTheService() {
        PW_ProviderRequestOutbox.save('Donation', 'Test', null, null);
        Id requestId = [SELECT Id FROM PW_Provider_Outbox__c WITH SYSTEM_MODE LIMIT 1].Id;
        List<PW_PublishProviderRequestsAction.Result> answers = PW_PublishProviderRequestsAction.publish(
            requests(new List<Id>{ requestId })
        );
        Assert.areEqual(1, answers.size(), 'One answer');
        Assert.areEqual(1, answers[0].sentCount, 'Sent');
        Assert.isNotNull(
            [SELECT PW_Sent_On__c FROM PW_Provider_Outbox__c WHERE Id = :requestId WITH SYSTEM_MODE].PW_Sent_On__c,
            'Sent On set'
        );
    }

    @IsTest
    static void splitsLargeFlowBatches() {
        PW_ServiceRegistry.setOverride('PW_ProviderSlotsRequestsService', new CountingRequests());
        List<Id> ids = new List<Id>();
        for (Integer i = 0; i < 401; i++) {
            ids.add(UserInfo.getUserId());
        }
        List<PW_PublishProviderRequestsAction.Result> answers = PW_PublishProviderRequestsAction.publish(requests(ids));
        Assert.areEqual(new List<Integer>{ 200, 200, 1 }, CALLS, 'Three calls');
        Assert.areEqual(401, answers.size(), 'One answer each');
        Assert.areEqual(1, answers[400].sentCount, 'The last group sent one');
        Assert.areEqual(200, answers[0].sentCount, 'The first group sent 200');
    }

    @IsTest
    static void aFailedGroupIsLoggedAndAnswersZero() {
        PW_ServiceRegistry.setOverride('PW_ProviderSlotsRequestsService', new PW_ProviderSlotsRequestsServiceStub());
        List<PW_PublishProviderRequestsAction.Result> answers = PW_PublishProviderRequestsAction.publish(
            requests(new List<Id>{ UserInfo.getUserId() })
        );
        Assert.areEqual(0, answers[0].sentCount, 'Nothing sent');
        Test.getEventBus().deliver();
        Assert.areEqual(
            1,
            [
                SELECT COUNT()
                FROM PW_Error_Log__c
                WHERE PW_Source__c = 'PW_PublishProviderRequestsAction'
                WITH SYSTEM_MODE
            ],
            'Logged once'
        );
    }

    private class CountingRequests implements PW_IProviderSlotsRequestsService {
        public Integer publishProviderRequests(List<Id> requestIds) {
            CALLS.add(requestIds.size());
            return requestIds.size();
        }
    }
}
