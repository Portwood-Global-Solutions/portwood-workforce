/**
 * Flow action for Hours.decideHours: approve or reject hours from a Flow. A thin wrapper; the rules
 * live in PW_HoursApprovalService.
 *
 * The action and field labels below are plain literals: Apex annotation values must be literals,
 * so they cannot come from score labels.
 */
public with sharing class PW_ApproveHoursAction {
    /**
     * Decides the hours in each request.
     * @param requests one request per Flow interview
     * @return one result per request
     */
    @InvocableMethod(
        label='Approve or Reject Hours'
        description='Approves or rejects hours lines, brings totals up to date, and checks for awards.'
        category='Portwood'
    )
    public static List<Result> decide(List<Request> requests) {
        List<Result> results = new List<Result>();
        for (Request request : requests) {
            PW_HoursDecisionDto decision = new PW_HoursDecisionDto();
            decision.recordIds = request.recordIds;
            decision.outcome = request.outcome;
            decision.adjustedHours = request.adjustedHours;
            decision.note = request.note;
            Result result = new Result();
            for (PW_RecordResultDto answer : PW_HoursServices.approval().decideHours(decision)) {
                result.recordIds.add(answer.recordId);
                result.errorKeys.add(answer.errorKey ?? '');
                result.allSucceeded = result.allSucceeded && answer.success == true;
            }
            results.add(result);
        }
        return results;
    }

    /**
     * What the Flow passes in.
     */
    public inherited sharing class Request {
        @InvocableVariable(label='Hours Line IDs' description='Assignments or Time Entries, 200 at most.' required=true)
        public List<Id> recordIds;
        @InvocableVariable(label='Outcome' description='Approved or Rejected.' required=true)
        public String outcome;
        @InvocableVariable(label='Adjusted Hours' description='Fix the number of hours first. Leave blank to keep it.')
        public Decimal adjustedHours;
        @InvocableVariable(label='Why Not Approved' description='Needed to reject. Shown to the person.')
        public String note;
    }

    /**
     * What the Flow gets back.
     */
    public inherited sharing class Result {
        @InvocableVariable(label='Hours Line IDs' description='The lines, in the order asked.')
        public List<Id> recordIds = new List<Id>();
        @InvocableVariable(label='Error Keys' description='One per line; blank when the line was decided.')
        public List<String> errorKeys = new List<String>();
        @InvocableVariable(label='All Succeeded' description='True when every line was decided.')
        public Boolean allSucceeded = true;
    }
}
