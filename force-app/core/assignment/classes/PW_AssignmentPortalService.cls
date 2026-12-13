/**
 * The Portal part of the Assignment service (score/contracts/assignment.yaml): a signed-in person
 * books a shift for themselves or for members of their group or household. Every operation takes
 * the identity PW_IdentityResolver resolved, refuses one without the self scope, and does its reads
 * and writes through PW_AssignmentPortalSystem, limited to that identity's scope. A booking follows
 * the same rules as a staff booking (PW_AssignmentBooking): eligible people fill the open spots,
 * then join the waitlist, and each gets PW_Shift_Confirmation or PW_Waitlist_Joined.
 *
 * Cancel, My Schedule, and the lead roster are not built yet; they answer the labeled not-built-yet
 * error, as the generated stub did.
 */
public with sharing class PW_AssignmentPortalService implements PW_IAssignmentPortalService {
    /** The most people one group sign-up books, while Eligibility checks one person at a time. */
    @TestVisible
    private static final Integer MAX_GROUP_SIGN_UP = 10;
    private static final String OVERLAP = 'Overlap';
    private static final Set<String> CLOSED = new Set<String>{ 'Cancelled', 'Completed' };

    private final PW_AssignmentPortalSystem data = new PW_AssignmentPortalSystem();
    private final PW_AssignmentPortalSelector selector = new PW_AssignmentPortalSelector(data);

    /**
     * The signed-in person claims an open shift; a full shift puts them on the waitlist.
     * @param identity the resolved portal identity
     * @param shiftId the shift
     * @return what happened
     */
    public PW_AssignmentResultDto claimShift(PW_Identity identity, Id shiftId) {
        Id me = signedIn(identity);
        PW_AssignmentResultDto answer = book(shiftId, new List<Id>{ me }, new Map<Id, Id>{ me => null })[0];
        if (answer.assignmentId == null) {
            throw refusal(answer);
        }
        return answer;
    }

    /**
     * A group leader or household manager books members of their own group or family onto one
     * shift. A member who cannot go comes back with the reasons and no booking.
     * @param identity the resolved portal identity
     * @param shiftId the shift
     * Eligibility checks one person at a time on the portal route, so one call books at most
     * MAX_GROUP_SIGN_UP people until Eligibility offers a bulk check.
     * @param contactIds the members, at most 10 different people
     * @return one result per member, in the order asked
     * @throws PW_Exception Asg_Too_Many_Members for more than 10 different people
     */
    public List<PW_AssignmentResultDto> claimShiftForMembers(PW_Identity identity, Id shiftId, List<Id> contactIds) {
        Id me = signedIn(identity);
        Map<Id, Id> groupOf = selector.bookableMembers(me, contactIds);
        List<Id> members = new List<Id>(new Set<Id>(contactIds));
        if (members.size() > MAX_GROUP_SIGN_UP) {
            throw PW_Exception.validation('PW_Error_Asg_Too_Many_Members', 'More than 10 people in one sign-up');
        }
        return book(shiftId, members, groupOf);
    }

    /**
     * Not built yet.
     * @param identity the resolved portal identity
     * @param assignmentId the booking
     * @param reason why
     * @return never returns
     */
    public PW_AssignmentResultDto cancelMyAssignment(PW_Identity identity, Id assignmentId, String reason) {
        signedIn(identity);
        throw PW_ContractSupport.notImplemented('Assignment.cancelMyAssignment');
    }

    /**
     * Not built yet.
     * @param identity the resolved portal identity
     * @param range the date range
     * @return never returns
     */
    public List<PW_AssignmentViewDto> listMySchedule(PW_Identity identity, PW_DateRangeDto range) {
        signedIn(identity);
        throw PW_ContractSupport.notImplemented('Assignment.listMySchedule');
    }

    /**
     * Not built yet.
     * @param identity the resolved portal identity
     * @param shiftId the shift
     * @return never returns
     */
    public List<PW_AssignmentViewDto> listLedRoster(PW_Identity identity, Id shiftId) {
        if (identity == null || !identity.hasScope(PW_Identity.SCOPE_LEAD)) {
            throw PW_Exception.notAuthorized('The session lacks the lead scope');
        }
        throw PW_ContractSupport.notImplemented('Assignment.listLedRoster');
    }

    // Books checked people on one shift by the shared booking rules.
    private List<PW_AssignmentResultDto> book(Id shiftId, List<Id> people, Map<Id, Id> groupOf) {
        PW_Shift__c shift = bookableShift(shiftId);
        Set<Id> asked = new Set<Id>(people);
        PW_AssignmentBooking.Plan plan = new PW_AssignmentBooking.Plan(shift, 'Portal');
        List<PW_Assignment__c> onShift = new List<PW_Assignment__c>();
        Set<Id> busy = new Set<Id>();
        for (PW_Assignment__c row : data.bookingsAround(shift, asked)) {
            if (row.PW_Shift__c == shift.Id) {
                onShift.add(row);
            } else {
                busy.add(row.PW_Contact__c);
            }
        }
        plan.noteBookings(onShift, asked);
        Set<Id> toCheck = plan.unbooked(asked);
        toCheck.removeAll(busy);
        Map<Id, PW_EligibilityResultDto> checks = data.eligibility(toCheck, shift.Id);
        List<PW_AssignmentResultDto> results = new List<PW_AssignmentResultDto>();
        for (Id contactId : people) {
            PW_EligibilityResultDto check = busy.contains(contactId)
                ? overlapping(contactId, shift.Id)
                : checks.get(contactId);
            results.add(plan.place(contactId, check, groupOf.get(contactId)));
        }
        data.insertBookings(plan.newBookings);
        plan.finish(PW_AssignmentBooking.NOTIFY_EMAIL);
        return results;
    }

    // Reads the shift, refusing one that is gone, hidden from the portal, over, or cancelled.
    private PW_Shift__c bookableShift(Id shiftId) {
        PW_Shift__c shift = selector.visibleShift(shiftId);
        if (CLOSED.contains(shift.PW_Status__c) || shift.PW_Start__c <= Datetime.now()) {
            throw PW_Exception.validation('PW_Error_Asg_Not_Eligible', 'The shift is closed or has started');
        }
        return shift;
    }

    // The answer for a person already booked on another shift at that time.
    private static PW_EligibilityResultDto overlapping(Id contactId, Id shiftId) {
        PW_EligibilityReasonDto reason = new PW_EligibilityReasonDto();
        reason.code = OVERLAP;
        reason.blocking = true;
        reason.messageKey = 'PW_Error_Asg_Overlap';
        PW_EligibilityResultDto check = new PW_EligibilityResultDto();
        check.contactId = contactId;
        check.shiftId = shiftId;
        check.eligible = false;
        check.reasons = new List<PW_EligibilityReasonDto>{ reason };
        return check;
    }

    private static PW_Exception refusal(PW_AssignmentResultDto answer) {
        for (PW_EligibilityReasonDto reason : answer.reasons) {
            if (reason.code == OVERLAP && reason.blocking == true) {
                return PW_Exception.validation('PW_Error_Asg_Overlap', 'The person has a shift at that time');
            }
        }
        return PW_Exception.validation('PW_Error_Asg_Not_Eligible', 'The person cannot take the shift');
    }

    private static Id signedIn(PW_Identity identity) {
        if (identity == null || !identity.hasScope(PW_Identity.SCOPE_SELF)) {
            throw PW_Exception.notAuthorized('The session lacks the self scope');
        }
        return identity.contactId;
    }
}
