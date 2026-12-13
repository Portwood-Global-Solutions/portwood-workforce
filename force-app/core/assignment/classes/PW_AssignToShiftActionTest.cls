/**
 * Tests for PW_AssignToShiftAction: the Flow inputs reach Assignment.assignPeople and its answer
 * comes back to the Flow.
 */
@IsTest(testFor='ApexClass:PW_AssignToShiftAction')
private class PW_AssignToShiftActionTest {
    @IsTest
    static void passesTheRequestAndReturnsTheAnswer() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            StaffDouble staff = new StaffDouble();
            PW_ServiceRegistry.setOverride('PW_AssignmentStaffService', staff);
            PW_AssignToShiftAction.Request request = new PW_AssignToShiftAction.Request();
            request.shiftId = PW_TestDataFactoryScheduling.shift().insertOne().Id;
            request.contactIds = new List<Id>(new Map<Id, Contact>(PW_TestDataFactory.createContacts(2)).keySet());

            List<PW_AssignToShiftAction.Result> results = PW_AssignToShiftAction.assign(
                new List<PW_AssignToShiftAction.Request>{ request }
            );

            Assert.areEqual('Email', staff.received.notify, 'notify defaults to Email');
            Assert.areEqual(request.shiftId, staff.received.shiftId, 'the shift is passed on');
            Assert.areEqual(1, results.size(), 'one result per request');
            Assert.areEqual(new List<String>{ 'Confirmed', 'Requested' }, results[0].statuses, 'each status');
            Assert.areEqual(1, results[0].placedCount, 'one person placed');
        }
    }

    private class StaffDouble implements PW_IAssignmentStaffService {
        PW_AssignRequestDto received;

        /**
         * Records the request and answers one placed and one not.
         * @param request the request
         * @return two results
         */
        public List<PW_AssignmentResultDto> assignPeople(PW_AssignRequestDto request) {
            received = request;
            PW_AssignmentResultDto placed = PW_AssignmentBooking.result(request.contactIds[0], request.shiftId);
            placed.status = 'Confirmed';
            placed.assignmentId = request.shiftId;
            return new List<PW_AssignmentResultDto>{
                placed,
                PW_AssignmentBooking.result(request.contactIds[1], request.shiftId)
            };
        }
        /**
         * Not used.
         * @param request not used
         * @return null
         */
        public List<PW_AssignmentResultDto> cancelAssignments(PW_CancelRequestDto request) {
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
