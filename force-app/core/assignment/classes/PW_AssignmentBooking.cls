/**
 * The booking rules every way of booking shares, staff and portal alike: who is confirmed, who
 * waits in line, and who cannot go (Plan), the Eligibility call, the Waitlists On setting, the
 * Assignment Changed events, and the result shapes. Reads and writes no records itself.
 */
public inherited sharing class PW_AssignmentBooking {
    public static final String CONFIRMED = 'Confirmed';
    public static final String WAITLISTED = 'Waitlisted';
    public static final String REQUESTED = 'Requested';
    public static final String CANCELLED = 'Cancelled';
    public static final String NOTIFY_EMAIL = 'Email';
    public static final String NOT_FOUND = 'PW_Error_Not_Found';
    public static final String TOO_MANY = 'PW_Error_Too_Many';
    public static final String MANAGE_LINK = 'manageLink';
    public static final String FIND_LINK = 'findShiftsLink';
    private static final String CAPACITY_FULL = 'CapacityFull';
    public static final Set<String> HOLDS_A_SPOT = new Set<String>{ CONFIRMED, 'Checked In' };
    private static final Set<String> CAN_CANCEL = new Set<String>{ REQUESTED, CONFIRMED, WAITLISTED, 'Checked In' };

    @TestVisible
    private static Boolean waitlistsOnOverride;
    @TestVisible
    private static List<PW_Assignment_Changed__e> published = new List<PW_Assignment_Changed__e>();

    /**
     * Asks Eligibility whether each person may take the shift.
     * @param contactIds the people
     * @param shiftId the shift
     * @return each person's answer by Contact Id
     */
    public static Map<Id, PW_EligibilityResultDto> eligibility(Set<Id> contactIds, Id shiftId) {
        Map<Id, PW_EligibilityResultDto> byContact = new Map<Id, PW_EligibilityResultDto>();
        if (contactIds.isEmpty()) {
            return byContact;
        }
        List<PW_EligibilityResultDto> answers = PW_EligibilityServices.checks()
            .checkEligibility(new List<Id>(contactIds), new List<Id>{ shiftId });
        for (PW_EligibilityResultDto answer : answers) {
            byContact.put(answer.contactId, answer);
        }
        return byContact;
    }

    /**
     * Says whether Waitlists On is checked in Portwood Settings (on when there is no setting).
     * @return true when full shifts take a waitlist
     */
    public static Boolean waitlistsOn() {
        if (waitlistsOnOverride != null) {
            return waitlistsOnOverride;
        }
        PW_Settings__mdt settings = PW_Settings__mdt.getInstance('Default');
        return settings == null || settings.PW_Waitlist_Enabled__c;
    }

    /**
     * Publishes Assignment Changed events, after the transaction commits.
     * @param events the events
     */
    public static void publish(List<PW_Assignment_Changed__e> events) {
        if (!events.isEmpty()) {
            EventBus.publish(events);
            published.addAll(events);
        }
    }

    /**
     * Builds one Assignment Changed event.
     * @param answer what happened to the booking, with its new status
     * @param oldStatus the status before, or null for a new booking
     * @return the event
     */
    public static PW_Assignment_Changed__e changeEvent(PW_AssignmentResultDto answer, String oldStatus) {
        return new PW_Assignment_Changed__e(
            PW_Record_Id__c = answer.assignmentId,
            PW_Shift_Id__c = answer.shiftId,
            PW_Contact_Id__c = answer.contactId,
            PW_Change_Type__c = answer.status == CANCELLED ? CANCELLED : 'Booked',
            PW_Old_Status__c = oldStatus,
            PW_New_Status__c = answer.status
        );
    }

    /**
     * Builds the labeled not-found error.
     * @param detail technical detail for logs
     * @return the exception to throw
     */
    public static PW_Exception notFound(String detail) {
        return new PW_Exception(detail).withLabelKey(NOT_FOUND);
    }

    /**
     * Builds the result for a person not booked yet: Requested, with no reasons.
     * @param contactId the person
     * @param shiftId the shift
     * @return the result
     */
    public static PW_AssignmentResultDto result(Id contactId, Id shiftId) {
        PW_AssignmentResultDto answer = new PW_AssignmentResultDto();
        answer.contactId = contactId;
        answer.shiftId = shiftId;
        answer.status = REQUESTED;
        answer.reasons = new List<PW_EligibilityReasonDto>();
        return answer;
    }

    /**
     * Builds the result for an existing booking.
     * @param row the booking
     * @return the result, with its status and waitlist place
     */
    public static PW_AssignmentResultDto resultOf(PW_Assignment__c row) {
        PW_AssignmentResultDto answer = result(row.PW_Contact__c, row.PW_Shift__c);
        answer.assignmentId = row.Id;
        answer.status = row.PW_Status__c;
        answer.waitlistPosition = row.PW_Waitlist_Position__c?.intValue();
        return answer;
    }

    /**
     * Decides, for one shift, who is confirmed, who joins the line, and who cannot go, in the order
     * people are placed. It reads and writes nothing: the caller saves newBookings and then calls
     * finish, which fills in the Assignment Ids, publishes the events, and queues the emails.
     */
    public inherited sharing class Plan {
        public final List<PW_Assignment__c> newBookings = new List<PW_Assignment__c>();
        public Boolean turnedAwayForSpace = false;
        private final PW_Shift__c shift;
        private final String source;
        private final Boolean waitlists = waitlistsOn();
        private final Map<Id, PW_Assignment__c> existing = new Map<Id, PW_Assignment__c>();
        private final List<PW_AssignmentResultDto> placed = new List<PW_AssignmentResultDto>();
        private Integer openSpots;
        private Integer lastPosition = 0;

        /**
         * Starts a plan for one shift.
         * @param shift the shift, read with its capacity, Filled count, status, role, and place
         * @param source the Source on new bookings: Console or Portal
         */
        public Plan(PW_Shift__c shift, String source) {
            this.shift = shift;
            this.source = source;
            if (!shift.PW_Open_Ended__c) {
                Decimal capacity = shift.PW_Capacity__c == null ? 0 : shift.PW_Capacity__c;
                Decimal filled = shift.PW_Filled__c == null ? 0 : shift.PW_Filled__c;
                openSpots = shift.PW_Status__c == 'Full' ? 0 : Integer.valueOf(Math.max(0, capacity - filled));
            }
        }

        /**
         * Takes in the shift's current bookings: these people's live bookings, and the line.
         * @param rows bookings on the shift that are not cancelled
         * @param contactIds the people being placed
         */
        public void noteBookings(List<PW_Assignment__c> rows, Set<Id> contactIds) {
            for (PW_Assignment__c row : rows) {
                if (contactIds.contains(row.PW_Contact__c)) {
                    existing.put(row.PW_Contact__c, row);
                }
                if (row.PW_Status__c == WAITLISTED && row.PW_Waitlist_Position__c != null) {
                    lastPosition = Math.max(lastPosition, row.PW_Waitlist_Position__c.intValue());
                }
            }
        }

        /**
         * The people with no live booking on the shift yet.
         * @param contactIds the people being placed
         * @return those still to place
         */
        public Set<Id> unbooked(Set<Id> contactIds) {
            Set<Id> left = contactIds.clone();
            left.removeAll(existing.keySet());
            return left;
        }

        /**
         * Places one person. A person already booked keeps that booking.
         * @param contactId the person
         * @param check Eligibility's answer for the person on this shift; none counts as not eligible
         * @param groupId the group the spot is booked through, or null
         * @return what happened to the person
         */
        public PW_AssignmentResultDto place(Id contactId, PW_EligibilityResultDto check, Id groupId) {
            PW_Assignment__c current = existing.get(contactId);
            if (current != null) {
                return resultOf(current);
            }
            PW_AssignmentResultDto answer = result(contactId, shift.Id);
            if (blocked(check, answer) || !takeSpot(answer)) {
                return answer;
            }
            newBookings.add(booking(contactId, groupId, answer));
            placed.add(answer);
            return answer;
        }

        /**
         * After newBookings are saved: fills in their Ids, publishes the events, and queues the
         * confirmation or waitlist emails.
         * @param notify Email to email each person booked, else None
         */
        public void finish(String notify) {
            List<PW_Assignment_Changed__e> events = new List<PW_Assignment_Changed__e>();
            PW_AssignmentNotices notices = new PW_AssignmentNotices();
            for (Integer i = 0; i < placed.size(); i++) {
                PW_AssignmentResultDto answer = placed[i];
                answer.assignmentId = newBookings[i].Id;
                events.add(changeEvent(answer, null));
                notices.booked(shift, answer, notify);
            }
            publish(events);
            notices.enqueue();
        }

        // Copies the reasons that matter onto the answer. Capacity is decided here, not by Eligibility.
        private Boolean blocked(PW_EligibilityResultDto check, PW_AssignmentResultDto answer) {
            if (check == null) {
                return true;
            }
            Boolean blocked = check.eligible != true && check.reasons == null;
            for (
                PW_EligibilityReasonDto reason : check.reasons == null
                    ? new List<PW_EligibilityReasonDto>()
                    : check.reasons
            ) {
                if (reason.code != CAPACITY_FULL) {
                    answer.reasons.add(reason);
                    blocked = blocked || reason.blocking == true;
                }
            }
            return blocked;
        }

        // Confirms the person, or puts them in line; false when the shift is full with no line.
        private Boolean takeSpot(PW_AssignmentResultDto answer) {
            if (openSpots == null || openSpots > 0) {
                answer.status = CONFIRMED;
                openSpots = openSpots == null ? null : openSpots - 1;
                return true;
            }
            if (waitlists) {
                answer.status = WAITLISTED;
                answer.waitlistPosition = ++lastPosition;
                return true;
            }
            turnedAwayForSpace = true;
            PW_EligibilityReasonDto full = new PW_EligibilityReasonDto();
            full.code = CAPACITY_FULL;
            full.blocking = true;
            full.messageKey = 'PW_Error_Asg_Shift_Full';
            answer.reasons.add(full);
            return false;
        }

        private PW_Assignment__c booking(Id contactId, Id groupId, PW_AssignmentResultDto answer) {
            String workerType = shift.PW_Role__r?.PW_Worker_Type__c;
            return new PW_Assignment__c(
                PW_Shift__c = shift.Id,
                PW_Contact__c = contactId,
                PW_Volunteer_Group__c = groupId,
                PW_Status__c = answer.status,
                PW_Source__c = source,
                PW_Worker_Type__c = workerType == null ? 'Volunteer' : workerType,
                PW_Waitlist_Position__c = answer.waitlistPosition
            );
        }
    }

    /**
     * The cancel steps every way of cancelling shares, staff and system alike. It reads and writes
     * nothing: the caller saves changes in its own access mode and then calls finish, which
     * publishes the Assignment Changed events and queues PW_Booking_Cancelled and the waitlist fill.
     * Bookings already cancelled or finished are left as they are.
     */
    public inherited sharing class Cancellation {
        public final List<PW_Assignment__c> changes = new List<PW_Assignment__c>();
        private final List<PW_AssignmentResultDto> results = new List<PW_AssignmentResultDto>();
        private final List<PW_Assignment_Changed__e> events = new List<PW_Assignment_Changed__e>();
        private final PW_AssignmentNotices notices = new PW_AssignmentNotices();

        /**
         * Plans the cancel of bookings read with their shift's name, start, and place.
         * @param rows the bookings
         * @param request the reason, and whether to email
         */
        public Cancellation(List<PW_Assignment__c> rows, PW_CancelRequestDto request) {
            for (PW_Assignment__c row : rows) {
                String oldStatus = row.PW_Status__c;
                if (CAN_CANCEL.contains(oldStatus)) {
                    changes.add(
                        new PW_Assignment__c(
                            Id = row.Id,
                            PW_Status__c = CANCELLED,
                            PW_Cancelled_On__c = Datetime.now(),
                            PW_Cancel_Reason__c = request.reason,
                            PW_Waitlist_Position__c = null
                        )
                    );
                    notices.cancelled(row, request.notify, oldStatus);
                    row.PW_Status__c = CANCELLED;
                    events.add(changeEvent(resultOf(row), oldStatus));
                }
                results.add(resultOf(row));
            }
        }

        /**
         * After changes are saved: publishes the events and queues the emails and the waitlist fill.
         * @return one result per booking, in the order read
         */
        public List<PW_AssignmentResultDto> finish() {
            publish(events);
            notices.enqueue();
            return results;
        }
    }
}
