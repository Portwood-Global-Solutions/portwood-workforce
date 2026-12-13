/**
 * The Staff part of the Assignment service (score/contracts/assignment.yaml): staff assign, cancel,
 * rate, and list rosters and schedules. Runs in user mode as the signed-in staff user: every query
 * goes through PW_AssignmentStaffSelector and every write uses AccessLevel.USER_MODE. The booking
 * rules shared with the portal part are in PW_AssignmentBooking, the roster lines in
 * PW_AssignmentViews, and the emails and waitlist fills in PW_AssignmentNotices.
 */
public with sharing class PW_AssignmentStaffService implements PW_IAssignmentStaffService {
    private static final Set<String> ACTIVE = new Set<String>{ 'Requested', 'Confirmed', 'Waitlisted', 'Checked In' };
    private static final Set<String> FINISHED = new Set<String>{ 'Checked In', 'Completed', 'No Show' };

    private final PW_AssignmentStaffSelector selector = new PW_AssignmentStaffSelector();

    /**
     * Puts people on one shift. Eligible people fill the open spots and then join the waitlist;
     * ineligible people come back as Requested with their reasons and get no Assignment.
     * @param request the shift, the people, and whether to email them
     * @return one result per person, in the order asked
     */
    public List<PW_AssignmentResultDto> assignPeople(PW_AssignRequestDto request) {
        Set<Id> contactIds = PW_AssignmentChecks.assign(request);
        PW_Shift__c shift = firstOrNotFound(selector.shiftsById(new Set<Id>{ request.shiftId }));
        if (selector.contactsById(contactIds).size() != contactIds.size()) {
            throw PW_AssignmentBooking.notFound('A person in the request is missing or hidden');
        }
        PW_AssignmentBooking.Plan plan = new PW_AssignmentBooking.Plan(shift, 'Console');
        plan.noteBookings(selector.openOnShift(shift.Id, contactIds), contactIds);
        Map<Id, PW_EligibilityResultDto> checks = PW_AssignmentBooking.eligibility(plan.unbooked(contactIds), shift.Id);
        List<PW_AssignmentResultDto> results = new List<PW_AssignmentResultDto>();
        for (Id contactId : contactIds) {
            results.add(plan.place(contactId, checks.get(contactId), request.groupId));
        }
        if (plan.turnedAwayForSpace) {
            throw PW_Exception.validation('PW_Error_Asg_Shift_Full', 'The shift is full and waitlists are off');
        }
        Database.insert(plan.newBookings, AccessLevel.USER_MODE);
        plan.finish(request.notify);
        return results;
    }

    /**
     * Cancels bookings, emails the people when asked, and hands the open spots to the waitlist after
     * the cancel commits. Bookings already cancelled or finished are returned unchanged.
     * @param request the bookings, the reason, and whether to email
     * @return one result per booking
     */
    public List<PW_AssignmentResultDto> cancelAssignments(PW_CancelRequestDto request) {
        Set<Id> ids = PW_AssignmentChecks.cancel(request);
        List<PW_Assignment__c> rows = selector.assignmentsById(ids);
        if (rows.size() != ids.size()) {
            throw PW_AssignmentBooking.notFound('An assignment in the request is missing or hidden');
        }
        PW_AssignmentNotices notices = new PW_AssignmentNotices();
        List<PW_Assignment__c> changes = new List<PW_Assignment__c>();
        List<PW_Assignment_Changed__e> events = new List<PW_Assignment_Changed__e>();
        List<PW_AssignmentResultDto> results = new List<PW_AssignmentResultDto>();
        for (PW_Assignment__c row : rows) {
            String oldStatus = row.PW_Status__c;
            if (ACTIVE.contains(oldStatus)) {
                changes.add(cancelled(row.Id, request.reason));
                notices.cancelled(row, request.notify, oldStatus);
                row.PW_Status__c = PW_AssignmentBooking.CANCELLED;
                events.add(PW_AssignmentBooking.changeEvent(PW_AssignmentBooking.resultOf(row), oldStatus));
            }
            results.add(PW_AssignmentBooking.resultOf(row));
        }
        Database.update(changes, AccessLevel.USER_MODE);
        PW_AssignmentBooking.publish(events);
        notices.enqueue();
        return results;
    }

    /**
     * Lists everyone on a shift, cancelled bookings included, with first-timers flagged.
     * @param shiftId the shift
     * @return one line per booking
     */
    public List<PW_AssignmentViewDto> listShiftRoster(Id shiftId) {
        firstOrNotFound(selector.shiftsById(new Set<Id>{ shiftId }));
        return PW_AssignmentViews.of(selector.rosterFor(shiftId));
    }

    /**
     * Lists one person's bookings on shifts that start in a date range, cancelled ones left out.
     * @param contactId the person
     * @param range the first and last day, both included
     * @return one line per booking, by start time
     */
    public List<PW_AssignmentViewDto> listPersonSchedule(Id contactId, PW_DateRangeDto range) {
        PW_AssignmentChecks.schedule(contactId, range);
        if (selector.contactsById(new Set<Id>{ contactId }).isEmpty()) {
            throw PW_AssignmentBooking.notFound('The person is missing or hidden');
        }
        Datetime fromTime = Datetime.newInstance(range.startDate, Time.newInstance(0, 0, 0, 0));
        Datetime toTime = Datetime.newInstance(range.endDate.addDays(1), Time.newInstance(0, 0, 0, 0));
        return PW_AssignmentViews.of(selector.scheduleFor(contactId, fromTime, toTime));
    }

    /**
     * Saves private staff ratings, 1 to 5, on finished bookings. A bad line fails alone.
     * @param ratings the ratings
     * @return one result per rating, in the order given
     */
    public List<PW_RecordResultDto> rateAssignments(List<PW_AssignmentRatingDto> ratings) {
        return new Ratings(ratings).save(selector);
    }

    private static PW_Assignment__c cancelled(Id assignmentId, String reason) {
        return new PW_Assignment__c(
            Id = assignmentId,
            PW_Status__c = PW_AssignmentBooking.CANCELLED,
            PW_Cancelled_On__c = Datetime.now(),
            PW_Cancel_Reason__c = reason,
            PW_Waitlist_Position__c = null
        );
    }

    private static PW_Shift__c firstOrNotFound(List<PW_Shift__c> shifts) {
        if (shifts.isEmpty()) {
            throw PW_AssignmentBooking.notFound('The shift is missing or hidden');
        }
        return shifts[0];
    }

    /**
     * Saves staff ratings. A bad line fails alone with its label key.
     */
    private inherited sharing class Ratings {
        private final List<PW_AssignmentRatingDto> ratings;

        /**
         * Takes the ratings to save.
         * @param ratings the ratings
         */
        public Ratings(List<PW_AssignmentRatingDto> ratings) {
            PW_AssignmentChecks.size(ratings == null ? 0 : ratings.size());
            this.ratings = ratings;
        }

        /**
         * Checks each line and saves the good ones.
         * @param selector the staff selector
         * @return one result per line
         */
        public List<PW_RecordResultDto> save(PW_AssignmentStaffSelector selector) {
            Map<Id, PW_Assignment__c> found = new Map<Id, PW_Assignment__c>(selector.assignmentsById(askedIds()));
            List<PW_RecordResultDto> results = new List<PW_RecordResultDto>();
            Map<Id, PW_RecordResultDto> pending = new Map<Id, PW_RecordResultDto>();
            List<PW_Assignment__c> changes = new List<PW_Assignment__c>();
            for (PW_AssignmentRatingDto rating : ratings) {
                Id assignmentId = rating?.assignmentId;
                PW_RecordResultDto line = line(assignmentId, error(rating, found.get(assignmentId), pending));
                if (line.success) {
                    pending.put(assignmentId, line);
                    changes.add(
                        new PW_Assignment__c(
                            Id = assignmentId,
                            PW_Staff_Rating__c = rating.rating,
                            PW_Rating_Note__c = String.isBlank(rating.note) ? null : rating.note
                        )
                    );
                }
                results.add(line);
            }
            List<Database.SaveResult> saves = Database.update(changes, false, AccessLevel.USER_MODE);
            for (Integer i = 0; i < saves.size(); i++) {
                if (!saves[i].isSuccess()) {
                    PW_RecordResultDto failed = pending.get(changes[i].Id);
                    failed.success = false;
                    failed.errorKey = PW_Exception.LABEL_VALIDATION;
                }
            }
            return results;
        }

        private Set<Id> askedIds() {
            Set<Id> ids = new Set<Id>();
            for (PW_AssignmentRatingDto rating : ratings) {
                ids.add(rating?.assignmentId);
            }
            ids.remove(null);
            return ids;
        }

        private String error(PW_AssignmentRatingDto rating, PW_Assignment__c row, Map<Id, PW_RecordResultDto> pending) {
            if (row == null) {
                return PW_AssignmentBooking.NOT_FOUND;
            }
            Boolean goodRating = rating.rating != null && rating.rating >= 1 && rating.rating <= 5;
            Boolean goodNote = rating.note == null || rating.note.length() <= 1000;
            Boolean once = !pending.containsKey(row.Id);
            return goodRating &&
                goodNote &&
                once &&
                FINISHED.contains(row.PW_Status__c)
                ? null
                : PW_Exception.LABEL_VALIDATION;
        }

        private PW_RecordResultDto line(Id recordId, String errorKey) {
            PW_RecordResultDto result = new PW_RecordResultDto();
            result.recordId = recordId;
            result.success = errorKey == null;
            result.errorKey = errorKey;
            return result;
        }
    }
}
