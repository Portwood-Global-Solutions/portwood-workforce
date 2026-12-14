/**
 * One Hours.applyRosterActions call (HRS-001): applies each tap to the Assignments in memory, then
 * saves the changed ones in one DML statement, publishes one Assignment Changed event per changed
 * Assignment, and queues Waitlist.promoteNext for shifts that lost someone to a no-show. Runs in user mode for staff;
 * PW_HoursRosterSystem runs it in system mode for a shift lead, after checking they lead the shift.
 */
public inherited sharing class PW_HoursRosterRun {
    private AccessLevel mode = AccessLevel.USER_MODE;
    private static final Integer EARLY_GRACE_MINUTES = 15;
    private static final String CHANGE_UNDONE = 'Undone';

    private final Map<Id, PW_Assignment__c> records;
    private final Map<Id, String> oldStatus = new Map<Id, String>();
    private final Map<Id, String> lastChange = new Map<Id, String>();
    private final Set<Id> noShowShifts = new Set<Id>();
    private final List<PW_Assignment__c> asRead = new List<PW_Assignment__c>();
    private PW_HoursRules.HoursByDay hoursByDay;

    /**
     * Starts a run over the Assignments the actions name.
     * @param records the Assignments, read with their shift's times, time zones, and approval mode
     */
    public PW_HoursRosterRun(Map<Id, PW_Assignment__c> records) {
        this.records = records;
        for (PW_Assignment__c record : records.values()) {
            asRead.add(
                new PW_Assignment__c(
                    Id = record.Id,
                    PW_Contact__c = record.PW_Contact__c,
                    PW_Hours__c = record.PW_Hours__c,
                    PW_Hours_Status__c = record.PW_Hours_Status__c,
                    PW_Shift__r = record.PW_Shift__r
                )
            );
        }
    }

    /**
     * Applies one tap in memory.
     * @param action the tap
     * @return the Assignment after the tap, or the reason it was refused
     */
    public PW_RosterActionResultDto apply(PW_RosterActionDto action) {
        PW_RosterActionResultDto result = new PW_RosterActionResultDto();
        result.assignmentId = action?.assignmentId;
        PW_Assignment__c record = action == null ? null : records.get(action.assignmentId);
        if (record == null) {
            result.errorKey = PW_HoursRosterRules.LABEL_NOT_FOUND;
            return result;
        }
        if (!oldStatus.containsKey(record.Id)) {
            oldStatus.put(record.Id, record.PW_Status__c);
        }
        result.errorKey = change(record, action.action, action.at ?? Datetime.now());
        result.status = record.PW_Status__c;
        result.checkedInAt = record.PW_Check_In_Time__c;
        result.checkedOutAt = record.PW_Check_Out_Time__c;
        result.hours = record.PW_Hours__c;
        return result;
    }

    /**
     * Saves every changed Assignment, publishes the events, and queues the waitlist. A row the
     * database refuses gets PW_Error_Validation on its results.
     * @param results the results apply returned, in order
     */
    public void save(List<PW_RosterActionResultDto> results) {
        if (lastChange.isEmpty()) {
            return;
        }
        List<PW_Assignment__c> changed = new List<PW_Assignment__c>();
        for (Id recordId : lastChange.keySet()) {
            changed.add(PW_HoursRosterRules.writable(records.get(recordId)));
        }
        List<Database.SaveResult> saves = PW_HoursRosterRules.updateEach(changed, mode);
        List<PW_Assignment_Changed__e> events = new List<PW_Assignment_Changed__e>();
        Set<Id> failed = new Set<Id>();
        for (Integer i = 0; i < saves.size(); i++) {
            PW_Assignment__c record = records.get(changed[i].Id);
            if (saves[i].isSuccess()) {
                events.add(
                    PW_HoursRosterRules.changedEvent(record, oldStatus.get(record.Id), lastChange.get(record.Id))
                );
            } else {
                failed.add(record.Id);
                noShowShifts.remove(record.PW_Shift__c);
            }
        }
        markFailed(results, failed);
        PW_HoursRosterRules.publish(events);
        if (!noShowShifts.isEmpty()) {
            System.enqueueJob(new PW_HoursPromoteNextJob(new List<Id>(noShowShifts)));
        }
    }

    private String change(PW_Assignment__c record, String action, Datetime at) {
        Integer daysAway = PW_HoursRosterRules.daysFromToday(record.PW_Shift__r);
        switch on action {
            when 'CheckIn' {
                return checkIn(record, at, daysAway == 0);
            }
            when 'CheckOut' {
                return checkOut(record, at);
            }
            when 'NoShow' {
                return noShow(record, daysAway <= 0);
            }
            when 'Undo' {
                return undo(record);
            }
            when else {
                return PW_Exception.LABEL_VALIDATION;
            }
        }
    }

    private String checkIn(PW_Assignment__c record, Datetime at, Boolean isShiftDay) {
        if (!isShiftDay) {
            return PW_HoursRosterRules.LABEL_NOT_TODAY;
        }
        if (record.PW_Status__c == PW_HoursRosterRules.STATUS_COMPLETED) {
            return PW_Exception.LABEL_VALIDATION;
        }
        if (record.PW_Status__c != PW_HoursRosterRules.STATUS_CHECKED_IN) {
            setState(record, PW_HoursRosterRules.STATUS_CHECKED_IN, at);
            lastChange.put(record.Id, PW_HoursRosterRules.STATUS_CHECKED_IN);
        }
        return null;
    }

    private String checkOut(PW_Assignment__c record, Datetime at) {
        Datetime checkedIn = record.PW_Check_In_Time__c;
        if (record.PW_Status__c != PW_HoursRosterRules.STATUS_CHECKED_IN || checkedIn == null) {
            return PW_HoursRosterRules.LABEL_NOT_CHECKED_IN;
        }
        if (at < checkedIn) {
            return PW_Exception.LABEL_VALIDATION;
        }
        setState(record, PW_HoursRosterRules.STATUS_COMPLETED, checkedIn);
        record.PW_Check_Out_Time__c = at;
        record.PW_Left_Early__c = at < record.PW_Shift__r.PW_End__c.addMinutes(-EARLY_GRACE_MINUTES);
        hoursByDay()
            .recordCheckOut(
                record,
                PW_HoursRules.hoursBetween(checkedIn, at),
                PW_HoursRules.hoursStatus(record.PW_Shift__r.PW_Role__r?.PW_Program__r?.PW_Hours_Approval_Mode__c)
            );
        lastChange.put(record.Id, PW_HoursRosterRules.STATUS_COMPLETED);
        return null;
    }

    private String noShow(PW_Assignment__c record, Boolean shiftDayHasCome) {
        if (!shiftDayHasCome) {
            return PW_HoursRosterRules.LABEL_NOT_TODAY;
        }
        if (record.PW_Status__c == PW_HoursRosterRules.STATUS_COMPLETED) {
            return PW_Exception.LABEL_VALIDATION;
        }
        if (record.PW_Status__c != PW_HoursRosterRules.STATUS_NO_SHOW) {
            setState(record, PW_HoursRosterRules.STATUS_NO_SHOW, null);
            lastChange.put(record.Id, PW_HoursRosterRules.STATUS_NO_SHOW);
            noShowShifts.add(record.PW_Shift__c);
        }
        return null;
    }

    private String undo(PW_Assignment__c record) {
        String status = record.PW_Status__c;
        if (status == PW_HoursRosterRules.STATUS_COMPLETED) {
            hoursByDay?.takeBack(record);
            setState(record, PW_HoursRosterRules.STATUS_CHECKED_IN, record.PW_Check_In_Time__c);
            record.PW_Hours_Status__c = PW_HoursRosterRules.HOURS_PENDING;
            lastChange.put(record.Id, CHANGE_UNDONE);
        } else if (status == PW_HoursRosterRules.STATUS_CHECKED_IN || status == PW_HoursRosterRules.STATUS_NO_SHOW) {
            setState(record, PW_HoursRosterRules.STATUS_CONFIRMED, null);
            lastChange.put(record.Id, CHANGE_UNDONE);
        }
        return null;
    }

    // The rest of each person's day, read once, at the first check-out in the run.
    private PW_HoursRules.HoursByDay hoursByDay() {
        if (hoursByDay == null) {
            hoursByDay = PW_HoursRules.aroundBookings(asRead, mode);
        }
        return hoursByDay;
    }

    private void setState(PW_Assignment__c record, String status, Datetime checkIn) {
        record.PW_Status__c = status;
        record.PW_Check_In_Time__c = checkIn;
        record.PW_Check_Out_Time__c = null;
        record.PW_Hours__c = null;
        record.PW_Left_Early__c = false;
    }

    private void markFailed(List<PW_RosterActionResultDto> results, Set<Id> failed) {
        for (PW_RosterActionResultDto result : results) {
            if (result.errorKey == null && failed.contains(result.assignmentId)) {
                result.errorKey = PW_Exception.LABEL_VALIDATION;
                result.status = oldStatus.get(result.assignmentId);
            }
        }
    }

    /**
     * Saves with the given access level instead of user mode.
     * @param level SYSTEM_MODE only from PW_HoursRosterSystem, after its lead and scope checks
     * @return this, to chain
     */
    public PW_HoursRosterRun inMode(AccessLevel level) {
        mode = level;
        return this;
    }
}
