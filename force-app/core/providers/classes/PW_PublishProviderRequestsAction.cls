/**
 * The Flow action the packaged flow PW_Provider_Request_Publish calls from its scheduled path, as
 * the Automated Process user, to send saved Outgoing Provider Requests (A32, RT-21). Passes the
 * requests to `ProviderSlots.publishProviderRequests` 200 at a time. Running it again for a request
 * already sent sends nothing, and a person who runs it publishes nothing, because no permission set
 * grants Create on the Provider Request event.
 */
public with sharing class PW_PublishProviderRequestsAction {
    private static final String LOG_SOURCE = 'PW_PublishProviderRequestsAction';

    /**
     * Sends saved provider requests.
     * @param requests one request per Flow interview
     * @return one answer per request, in order: how many its group of up to 200 sent
     */
    @InvocableMethod(
        label='Publish Provider Requests'
        description='Sends saved Outgoing Provider Requests as signed Provider Request events.'
        category='Portwood'
    )
    public static List<Result> publish(List<Request> requests) {
        List<Result> answers = new List<Result>();
        Integer size = PW_ProviderSlotsRequestsService.MAX_ITEMS;
        for (Integer start = 0; start < requests.size(); start += size) {
            List<Id> batch = new List<Id>();
            for (Integer i = start; i < Math.min(start + size, requests.size()); i++) {
                batch.add(requests[i].requestId);
            }
            Integer sent = publishBatch(batch);
            for (Integer i = 0; i < batch.size(); i++) {
                Result answer = new Result();
                answer.sentCount = sent;
                answers.add(answer);
            }
        }
        return answers;
    }

    // A failed batch is logged and left unsent; the hourly PW_ProviderRequestJob tries it again.
    private static Integer publishBatch(List<Id> batch) {
        try {
            return PW_ProviderSlotsServices.requests().publishProviderRequests(batch);
        } catch (Exception error) {
            PW_ErrorLog.log(LOG_SOURCE, error);
            return 0;
        }
    }

    /** One saved request to send. */
    public class Request {
        @InvocableVariable(label='Request ID' description='The Outgoing Provider Request to send.' required=true)
        public Id requestId;
    }

    /** What the call sent. */
    public class Result {
        @InvocableVariable(
            label='Sent Count'
            description='How many requests were sent in the group of up to 200 this one was in.'
        )
        public Integer sentCount;
    }
}
