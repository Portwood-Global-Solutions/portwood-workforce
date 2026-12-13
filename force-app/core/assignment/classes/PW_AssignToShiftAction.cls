/**
 * Flow action for Assignment.assignPeople: staff put people on one shift from a Flow. A thin
 * wrapper; the rules live in PW_AssignmentStaffService.
 *
 * The action and field labels below are plain literals: Apex annotation values must be literals,
 * so they cannot come from score labels.
 */
public with sharing class PW_AssignToShiftAction {
    /**
     * Assigns the people in each request to its shift.
     * @param requests one request per Flow interview
     * @return one result per request
     */
    @InvocableMethod(
        label='Assign People to a Shift'
        description='Books people on a shift. Eligible people fill open spots, then the waitlist.'
        category='Portwood'
    )
    public static List<Result> assign(List<Request> requests) {
        List<Result> results = new List<Result>();
        for (Request request : requests) {
            PW_AssignRequestDto dto = new PW_AssignRequestDto();
            dto.shiftId = request.shiftId;
            dto.contactIds = request.contactIds;
            dto.groupId = request.groupId;
            dto.notify = String.isBlank(request.notify) ? PW_AssignmentBooking.NOTIFY_EMAIL : request.notify;
            dto.overrideReason = request.overrideReason;
            results.add(toResult(PW_AssignmentServices.staff().assignPeople(dto)));
        }
        return results;
    }

    private static Result toResult(List<PW_AssignmentResultDto> answers) {
        Result result = new Result();
        for (PW_AssignmentResultDto answer : answers) {
            result.assignmentIds.add(answer.assignmentId);
            result.statuses.add(answer.status);
            result.placedCount += answer.assignmentId == null ? 0 : 1;
        }
        return result;
    }

    /**
     * What the Flow passes in.
     */
    public inherited sharing class Request {
        @InvocableVariable(label='Shift ID' description='The shift to book.' required=true)
        public Id shiftId;
        @InvocableVariable(label='Person IDs' description='The people to book.' required=true)
        public List<Id> contactIds;
        @InvocableVariable(label='Group ID' description='The group they come with, if any.')
        public Id groupId;
        @InvocableVariable(label='Notify' description='Email or None. Email if blank.')
        public String notify;
        @InvocableVariable(label='Override Reason' description='Why staff book someone who is missing something.')
        public String overrideReason;
    }

    /**
     * What the Flow gets back: one entry per person in each list, in the order asked.
     */
    public inherited sharing class Result {
        @InvocableVariable(label='Assignment IDs' description='One per person, blank if not booked.')
        public List<Id> assignmentIds = new List<Id>();
        @InvocableVariable(label='Statuses' description='One per person, in the order asked.')
        public List<String> statuses = new List<String>();
        @InvocableVariable(label='Number Placed' description='How many people were booked or put in line.')
        public Integer placedCount = 0;
    }
}
