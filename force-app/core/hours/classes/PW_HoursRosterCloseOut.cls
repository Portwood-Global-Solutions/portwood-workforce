/**
 * One Hours.closeOutShift call (HRS-001, decision D4): the people who came are Completed with
 * their Hours and Hours Status recorded, the people who did not are No Show, and the Shift is
 * Completed, all in one DML statement; one Assignment Changed event goes out per changed
 * Assignment; then PW_HoursThankYouJob sends the people who came a PW_Thank_You email after the
 * close-out commits. Someone who never checked out
 * gets the shift's length; someone who left early gets check-in to the time they left. Runs in user mode for staff;
 * PW_HoursRosterSystem runs it in system mode for a shift lead, after checking they lead the shift.
 */
public inherited sharing class PW_HoursRosterCloseOut {
    private AccessLevel mode = AccessLevel.USER_MODE;
    private static final String TEMPLATE_THANK_YOU = 'PW_Thank_You';

    private final PW_Shift__c shift;
    private final String hoursStatus;
    private PW_HoursRules.HoursByDay hoursByDay;
    private final Map<Id, PW_Assignment__c> roster;
    private final List<PW_Assignment__c> changed = new List<PW_Assignment__c>();
    private final List<PW_Assignment_Changed__e> events = new List<PW_Assignment_Changed__e>();
    private final List<PW_Assignment__c> thanked = new List<PW_Assignment__c>();
    private final PW_CloseOutResultDto result = new PW_CloseOutResultDto();

    /**
     * Starts closing out a shift.
     * @param shift the Shift, read with its roster and who approves its hours
     */
    public PW_HoursRosterCloseOut(PW_Shift__c shift) {
        this.shift = shift;
        this.hoursStatus = PW_HoursRules.hoursStatus(shift.PW_Role__r?.PW_Program__r?.PW_Hours_Approval_Mode__c);
        this.roster = new Map<Id, PW_Assignment__c>(shift.PW_Assignments__r);
        for (PW_Assignment__c record : roster.values()) {
            record.PW_Shift__r = shift;
        }
        result.shiftId = shift.Id;
        result.completed = 0;
        result.noShows = 0;
        result.hoursRecorded = 0;
        result.thankYousQueued = 0;
    }

    /**
     * Closes out the shift and sends the thank-yous. A failed send is logged and never undoes
     * the close-out.
     * @param request the Close out wizard's answers, already checked
     * @return what closing out did
     */
    public PW_CloseOutResultDto run(PW_CloseOutRequestDto request) {
        Map<Id, Datetime> leftAt = new Map<Id, Datetime>();
        for (PW_EarlyLeaveDto early : PW_HoursRosterChecks.orEmpty(request.leftEarly)) {
            leftAt.put(early.assignmentId, early.leftAt);
        }
        Set<Id> attended = new Set<Id>(PW_HoursRosterChecks.orEmpty(request.attendedAssignmentIds));
        attended.addAll(leftAt.keySet());
        Set<Id> missed = new Set<Id>(PW_HoursRosterChecks.orEmpty(request.noShowAssignmentIds));
        hoursByDay = PW_HoursRules.aroundBookings(changing(attended, missed, leftAt), mode);
        for (Id assignmentId : attended) {
            attend(onRoster(assignmentId), leftAt.get(assignmentId));
        }
        for (Id assignmentId : missed) {
            markNoShow(onRoster(assignmentId));
        }
        save();
        result.thankYousQueued = thank(request.thankYouNote);
        return result;
    }

    private PW_Assignment__c onRoster(Id assignmentId) {
        PW_Assignment__c record = roster.get(assignmentId);
        if (record == null) {
            throw PW_HoursRosterRules.invalid('Assignment ' + assignmentId + ' is not on the shift');
        }
        return record;
    }

    private void attend(PW_Assignment__c record, Datetime leftAt) {
        result.completed++;
        if (record.PW_Contact__c != null) {
            thanked.add(record);
        }
        if (keepsHours(record, leftAt)) {
            result.hoursRecorded += record.PW_Hours__c;
            return;
        }
        String old = record.PW_Status__c;
        record.PW_Check_In_Time__c = record.PW_Check_In_Time__c ?? shift.PW_Start__c;
        record.PW_Check_Out_Time__c = leftAt ?? record.PW_Check_Out_Time__c ?? shift.PW_End__c;
        record.PW_Status__c = PW_HoursRosterRules.STATUS_COMPLETED;
        record.PW_Left_Early__c = leftAt != null;
        hoursByDay.recordCheckOut(
            record,
            PW_HoursRules.hoursBetween(record.PW_Check_In_Time__c, record.PW_Check_Out_Time__c),
            hoursStatus
        );
        result.hoursRecorded += record.PW_Hours__c;
        keep(record, old);
    }

    // A person already checked out keeps their hours unless the close-out says they left early.
    private static Boolean keepsHours(PW_Assignment__c record, Datetime leftAt) {
        return record.PW_Status__c == PW_HoursRosterRules.STATUS_COMPLETED &&
            record.PW_Hours__c != null &&
            leftAt == null;
    }

    // The bookings whose hours this close-out sets or clears, as read; the day's other hours stay
    // counted. Reads nothing when no one's hours are set.
    private List<PW_Assignment__c> changing(Set<Id> attended, Set<Id> missed, Map<Id, Datetime> leftAt) {
        List<PW_Assignment__c> bookings = new List<PW_Assignment__c>();
        for (Id assignmentId : attended) {
            PW_Assignment__c record = roster.get(assignmentId);
            if (record != null && !keepsHours(record, leftAt.get(assignmentId))) {
                bookings.add(record);
            }
        }
        if (bookings.isEmpty()) {
            return bookings;
        }
        for (Id assignmentId : missed) {
            if (roster.containsKey(assignmentId)) {
                bookings.add(roster.get(assignmentId));
            }
        }
        return bookings;
    }

    private void markNoShow(PW_Assignment__c record) {
        result.noShows++;
        if (record.PW_Status__c == PW_HoursRosterRules.STATUS_NO_SHOW) {
            return;
        }
        String old = record.PW_Status__c;
        record.PW_Status__c = PW_HoursRosterRules.STATUS_NO_SHOW;
        record.PW_Check_In_Time__c = null;
        record.PW_Check_Out_Time__c = null;
        record.PW_Hours__c = null;
        record.PW_Left_Early__c = false;
        keep(record, old);
    }

    private void keep(PW_Assignment__c record, String old) {
        changed.add(PW_HoursRosterRules.writable(record));
        events.add(PW_HoursRosterRules.changedEvent(record, old, record.PW_Status__c));
    }

    private void save() {
        List<SObject> records = new List<SObject>();
        records.addAll(changed);
        if (shift.PW_Status__c != PW_HoursRosterRules.STATUS_COMPLETED) {
            records.add(new PW_Shift__c(Id = shift.Id, PW_Status__c = PW_HoursRosterRules.STATUS_COMPLETED));
        }
        if (!records.isEmpty()) {
            PW_HoursRosterRules.updateAll(records, mode);
        }
        PW_HoursRosterRules.publish(events);
    }

    private Integer thank(String note) {
        if (thanked.isEmpty()) {
            return 0;
        }
        List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
        for (PW_Assignment__c record : thanked) {
            PW_TemplatedSendDto send = new PW_TemplatedSendDto();
            send.contactId = record.PW_Contact__c;
            send.templateKey = TEMPLATE_THANK_YOU;
            send.relatedRecordId = record.Id;
            send.mergeValues = new Map<String, String>{
                'shiftName' => shift.Name,
                'hours' => String.valueOf(record.PW_Hours__c),
                'note' => String.isBlank(note) ? '' : note.trim()
            };
            sends.add(send);
        }
        // Sent after the close-out commits, so the emails never hold up or undo the hours.
        System.enqueueJob(new PW_HoursThankYouJob(sends, shift.Id));
        return sends.size();
    }

    /**
     * Saves with the given access level instead of user mode.
     * @param level SYSTEM_MODE only from PW_HoursRosterSystem, after its lead and scope checks
     * @return this, to chain
     */
    public PW_HoursRosterCloseOut inMode(AccessLevel level) {
        mode = level;
        return this;
    }
}
