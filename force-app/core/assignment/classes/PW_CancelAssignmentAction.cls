/**
 * Flow action for Assignment.cancelAssignments: staff take people off shifts from a Flow. A thin
 * wrapper; the rules live in PW_AssignmentStaffService.
 *
 * The action and field labels below are plain literals: Apex annotation values must be literals,
 * so they cannot come from score labels.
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
        @InvocableVariable(label='Assignment IDs' description='The bookings to cancel.' required=true)
        public List<Id> assignmentIds;
        @InvocableVariable(label='Reason' description='Why, up to 255 characters.')
        public String reason;
        @InvocableVariable(label='Notify' description='Email or None. Email if blank.')
        public String notify;
    }

    /**
     * What the Flow gets back.
     */
    public inherited sharing class Result {
        @InvocableVariable(label='Statuses' description='One per booking, in the order asked.')
        public List<String> statuses = new List<String>();
    }
}
