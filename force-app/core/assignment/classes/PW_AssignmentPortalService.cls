/**
 * The Portal part of the Assignment service (score/contracts/assignment.yaml): a signed-in person
 * books a shift for themselves or for members of their group or household. Every operation takes
 * the identity PW_IdentityResolver resolved, refuses one without the self scope, and does its reads
 * and writes through PW_AssignmentPortalSystem, limited to that identity's scope. A booking follows
 * the same rules as a staff booking (PW_AssignmentBooking): eligible people fill the open spots,
 * then join the waitlist, and each gets PW_Shift_Confirmation or PW_Waitlist_Joined.
 *
 * The person can also cancel one of their own bookings until the cancel cutoff, list their own
 * schedule, and, as a shift lead, list the shifts they lead and see the roster of one they lead
 * today.
 */
public with sharing class PW_AssignmentPortalService implements PW_IAssignmentPortalService {
    private static final String OVERLAP = 'Overlap';
    private static final Integer MAX_REASON = 255;
    private static final Integer MAX_LED_DAYS = 31;
    private static final Decimal DEFAULT_CUTOFF_HOURS = 2;
    private static final Set<String> CANCELLABLE = new Set<String>{ 'Requested', 'Confirmed', 'Waitlisted' };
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
     * @param contactIds the members, at most 50
     * @return one result per member, in the order asked
     */
    public List<PW_AssignmentResultDto> claimShiftForMembers(PW_Identity identity, Id shiftId, List<Id> contactIds) {
        Id me = signedIn(identity);
        Map<Id, Id> groupOf = selector.bookableMembers(me, contactIds);
        List<Id> members = new List<Id>(new Set<Id>(contactIds));
        return book(shiftId, members, groupOf);
    }

    /**
     * The signed-in person cancels one of their own bookings until the cancel cutoff (Cancel
     * Cutoff Hours Before, default 2). PW_Booking_Cancelled and the waitlist fill run in a
     * Queueable after the cancel commits.
     * @param identity the resolved portal identity
     * @param assignmentId the booking
     * @param reason why, up to 255 characters
     * @return the booking as it now is
     */
    public PW_AssignmentResultDto cancelMyAssignment(PW_Identity identity, Id assignmentId, String reason) {
        Id me = signedIn(identity);
        if (reason != null && reason.length() > MAX_REASON) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'The reason is over 255 characters');
        }
        PW_Assignment__c booking = selector.ownBooking(me, assignmentId);
        String oldStatus = booking.PW_Status__c;
        if (oldStatus == PW_AssignmentBooking.CANCELLED) {
            return PW_AssignmentBooking.resultOf(booking);
        }
        if (!CANCELLABLE.contains(oldStatus) || Datetime.now() > cutoff(booking.PW_Shift__r.PW_Start__c)) {
            throw PW_Exception.validation('PW_Error_Asg_Too_Late_To_Cancel', 'Past the cancel cutoff');
        }
        data.saveCancel(
            new PW_Assignment__c(
                Id = booking.Id,
                PW_Status__c = PW_AssignmentBooking.CANCELLED,
                PW_Cancelled_On__c = Datetime.now(),
                PW_Cancel_Reason__c = reason,
                PW_Waitlist_Position__c = null
            )
        );
        booking.PW_Status__c = PW_AssignmentBooking.CANCELLED;
        PW_AssignmentResultDto answer = PW_AssignmentBooking.resultOf(booking);
        PW_AssignmentBooking.publish(
            new List<PW_Assignment_Changed__e>{ PW_AssignmentBooking.changeEvent(answer, oldStatus) }
        );
        PW_AssignmentNotices notices = new PW_AssignmentNotices();
        notices.cancelled(booking, PW_AssignmentBooking.NOTIFY_EMAIL, oldStatus);
        notices.enqueue();
        return answer;
    }

    /**
     * The signed-in person's own bookings on shifts that start in a date range, cancelled ones
     * left out.
     * @param identity the resolved portal identity
     * @param range the first and last day, both included
     * @return one line per booking, by start time
     */
    public List<PW_AssignmentViewDto> listMySchedule(PW_Identity identity, PW_DateRangeDto range) {
        Id me = signedIn(identity);
        PW_AssignmentChecks.schedule(me, range);
        Datetime fromTime = Datetime.newInstance(range.startDate, Time.newInstance(0, 0, 0, 0));
        Datetime toTime = Datetime.newInstance(range.endDate.addDays(1), Time.newInstance(0, 0, 0, 0));
        return PW_AssignmentViews.of(data.scheduleOf(me, fromTime, toTime));
    }

    /**
     * The roster of a shift the signed-in lead leads today, first-timers flagged.
     * @param identity the resolved portal identity, with the lead scope
     * @param shiftId the shift
     * @return one line per booking, cancelled ones left out
     */
    public List<PW_AssignmentViewDto> listLedRoster(PW_Identity identity, Id shiftId) {
        selector.ledToday(leading(identity), shiftId);
        return PW_AssignmentViews.of(data.rosterOfLed(shiftId));
    }

    /**
     * The shifts the signed-in lead leads from one day to another, soonest first, at most 50.
     * @param identity the resolved portal identity, with the lead scope
     * @param fromDate the first day
     * @param toDate the last day, at most 31 days after fromDate
     * @return the shifts
     */
    public List<PW_ShiftViewDto> listMyLedShifts(PW_Identity identity, Date fromDate, Date toDate) {
        Id me = leading(identity);
        PW_DateRangeDto range = new PW_DateRangeDto();
        range.startDate = fromDate;
        range.endDate = toDate;
        PW_AssignmentChecks.schedule(me, range);
        if (fromDate.daysBetween(toDate) > MAX_LED_DAYS) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'The range is over 31 days');
        }
        return data.shiftsLedBy(me, fromDate, toDate);
    }

    // The latest time a booking on a shift that starts then can be cancelled here.
    private static Datetime cutoff(Datetime startsAt) {
        Decimal hours = PW_Settings__mdt.getInstance('Default')?.PW_Cancel_Cutoff_Hours__c ?? DEFAULT_CUTOFF_HOURS;
        return startsAt.addMinutes(-(hours * 60).intValue());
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

    private static Id leading(PW_Identity identity) {
        return scoped(identity, PW_Identity.SCOPE_LEAD);
    }

    private static Id signedIn(PW_Identity identity) {
        return scoped(identity, PW_Identity.SCOPE_SELF);
    }

    // The session's Contact, when the session has the scope; Not_Authorized otherwise.
    private static Id scoped(PW_Identity identity, String scope) {
        if (identity?.hasScope(scope) != true) {
            throw PW_Exception.notAuthorized('The session lacks the ' + scope + ' scope');
        }
        return identity.contactId;
    }
}
