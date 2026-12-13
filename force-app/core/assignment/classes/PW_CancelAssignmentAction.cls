/**
 * Flow action for Assignment.cancelAssignments: staff take people off shifts from a Flow. A thin
 * wrapper; the rules live in PW_AssignmentStaffService.
 */
public with sharing class PW_CancelAssignmentAction {
    /**
     * Cancels the assignments in each request.
     * @param requests one request per Flow interview
     * @return one result per request
     */
    @InvocableMethod(
        label='Cancel Assignments'
        description='Cancels bookings, emails the people if asked, and fills open spots from the waitlist.'
        category='Portwood'
    )
    public static List<Result> cancel(List<Request> requests) {
        List<Result> results = new List<Result>();
        for (Request request : requests) {
            PW_CancelRequestDto dto = new PW_CancelRequestDto();
            dto.assignmentIds = request.assignmentIds;
            dto.reason = request.reason;
            dto.notify = String.isBlank(request.notify) ? PW_AssignmentBooking.NOTIFY_EMAIL : request.notify;
            Result result = new Result();
            for (PW_AssignmentResultDto answer : PW_AssignmentServices.staff().cancelAssignments(dto)) {
                result.statuses.add(answer.status);
            }
            results.add(result);
        }
        return results;
    }

    /**
     * What the Flow passes in.
     */
    public inherited sharing class Request {
        @InvocableVariable(label='Assignment IDs' required=true)
        public List<Id> assignmentIds;
        @InvocableVariable(label='Reason')
        public String reason;
        @InvocableVariable(label='Notify (Email or None)')
        public String notify;
    }

    /**
     * What the Flow gets back.
     */
    public inherited sharing class Result {
        @InvocableVariable(label='Statuses')
        public List<String> statuses = new List<String>();
    }
}
