/**
 * Tests for PW_CancelAssignmentAction: the Flow inputs reach Assignment.cancelAssignments and its
 * answer comes back to the Flow.
 */
@IsTest(testFor='ApexClass:PW_CancelAssignmentAction')
private class PW_CancelAssignmentActionTest {
    @IsTest
    static void passesTheRequestAndReturnsTheAnswer() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            CancelDouble staff = new CancelDouble();
            PW_ServiceRegistry.setOverride('PW_AssignmentStaffService', staff);
            PW_CancelAssignmentAction.Request request = new PW_CancelAssignmentAction.Request();
            request.assignmentIds = new List<Id>{ PW_TestDataFactoryScheduling.assignment().insertOne().Id };
            request.reason = 'Weather';
            request.notify = 'None';

            List<PW_CancelAssignmentAction.Result> results = PW_CancelAssignmentAction.cancel(
                new List<PW_CancelAssignmentAction.Request>{ request }
            );

            Assert.areEqual('None', staff.received.notify, 'notify is passed on');
            Assert.areEqual('Weather', staff.received.reason, 'the reason is passed on');
            Assert.areEqual(new List<String>{ 'Cancelled' }, results[0].statuses, 'the status comes back');
        }
    }

    private class CancelDouble implements PW_IAssignmentStaffService {
        PW_CancelRequestDto received;

        /**
         * Records the request and answers Cancelled.
         * @param request the request
         * @return one result
         */
        public List<PW_AssignmentResultDto> cancelAssignments(PW_CancelRequestDto request) {
            received = request;
            PW_AssignmentResultDto answer = PW_AssignmentBooking.result(null, null);
            answer.status = 'Cancelled';
            return new List<PW_AssignmentResultDto>{ answer };
        }
        /**
         * Not used.
         * @param request not used
         * @return null
         */
        public List<PW_AssignmentResultDto> assignPeople(PW_AssignRequestDto request) {
            return null;
        }
        /**
         * Not used.
         * @param shiftId not used
         * @return null
         */
        public List<PW_AssignmentViewDto> listShiftRoster(Id shiftId) {
            return null;
        }
        /**
         * Not used.
         * @param contactId not used
         * @param range not used
         * @return null
         */
        public List<PW_AssignmentViewDto> listPersonSchedule(Id contactId, PW_DateRangeDto range) {
            return null;
        }
        /**
         * Not used.
         * @param ratings not used
         * @return null
         */
        public List<PW_RecordResultDto> rateAssignments(List<PW_AssignmentRatingDto> ratings) {
            return null;
        }
    }
}
