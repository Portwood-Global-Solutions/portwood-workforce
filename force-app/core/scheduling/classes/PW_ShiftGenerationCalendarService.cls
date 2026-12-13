/**
 * The Calendar part of the ShiftGeneration service (score/contracts/shift-generation.yaml):
 * one-off shifts, the calendar, bulk edit, copy, and cancel. Runs in user mode as the signed-in
 * staff user; every query is in PW_ShiftGenerationCalendarSelector. Emails go through
 * Messaging.sendTemplated and waitlist moves through Waitlist.promoteNext.
 */
public with sharing class PW_ShiftGenerationCalendarService implements PW_IShiftGenerationCalendarService {
    // 1 when a shift counts people, 0 for a drop-in (Open-Ended) one, keyed by openEnded (blank
    // means not a drop-in): the fewest People Needed, and what People Needed is multiplied by.
    private static final Map<Boolean, Integer> COUNTS_PEOPLE = new Map<Boolean, Integer>{
        true => 0,
        false => 1,
        null => 1
    };
    private static final String LABEL_VALIDATION = PW_Exception.LABEL_VALIDATION;
    private static final String LABEL_ENDS_BEFORE_START = 'PW_Error_Shf_Ends_Before_Start';
    private static final String LABEL_TOO_MANY = 'PW_Error_Too_Many';
    private static final String LABEL_TOO_MANY_SHIFTS = 'PW_Error_Shf_Too_Many_Shifts';
    private static final String LABEL_NOT_FOUND = 'PW_Error_Not_Found';
    private static final String STATUS_OPEN = 'Open';
    private static final Integer MAX_IDS = 200;
    private static final Integer MAX_REASON = 1000;
    private static final Integer MAX_RANGE_DAYS = 92;
    private static final Integer DEFAULT_SHIFT_LIMIT = 500;
    private static final Set<String> VISIBILITIES = new Set<String>{
        'Same as Role',
        'Public',
        'Volunteers Only',
        'Invite Only'
    };
    private static final Set<StatusCode> DENIED = new Set<StatusCode>{
        StatusCode.INSUFFICIENT_ACCESS_OR_READONLY,
        StatusCode.INSUFFICIENT_ACCESS_ON_CROSS_REFERENCE_ENTITY,
        StatusCode.CANNOT_INSERT_UPDATE_ACTIVATE_ENTITY
    };

    private final PW_ShiftGenerationCalendarSelector selector;

    /**
     * Builds the service. Touches no data.
     */
    public PW_ShiftGenerationCalendarService() {
        this.selector = new PW_ShiftGenerationCalendarSelector();
    }

    /**
     * Make one shift by hand. With openEnded the shift is a drop-in: Open-Ended, People Needed 0.
     * @param draft the shift's role, times, people needed, and optional place, event, and lead
     * @return the saved shift as the calendar shows it
     */
    public PW_ShiftViewDto createShift(PW_ShiftDraftDto draft) {
        require(draft != null, LABEL_VALIDATION);
        require(
            isIdOf(draft.roleId, PW_Role__c.SObjectType, false) &&
                isIdOf(draft.eventId, PW_Event__c.SObjectType, true) &&
                isIdOf(draft.locationId, PW_Location__c.SObjectType, true) &&
                isIdOf(draft.leadContactId, Contact.SObjectType, true),
            LABEL_VALIDATION
        );
        require(
            draft.startsAt != null &&
                draft.endsAt != null &&
                (draft.capacity ?? 0) >= COUNTS_PEOPLE.get(draft.openEnded) &&
                isVisibility(draft.visibility),
            LABEL_VALIDATION
        );
        require(draft.endsAt > draft.startsAt, LABEL_ENDS_BEFORE_START);
        PW_Shift__c shift = new PW_Shift__c(
            PW_Role__c = draft.roleId,
            PW_Event__c = draft.eventId,
            PW_Start__c = draft.startsAt,
            PW_End__c = draft.endsAt,
            PW_Capacity__c = (draft.capacity ?? 0) * COUNTS_PEOPLE.get(draft.openEnded),
            PW_Open_Ended__c = draft.openEnded == true,
            PW_Location__c = draft.locationId,
            PW_Visibility__c = String.isBlank(draft.visibility) ? 'Same as Role' : draft.visibility,
            PW_Lead_Contact__c = draft.leadContactId,
            PW_Status__c = STATUS_OPEN
        );
        insertAll(new List<PW_Shift__c>{ shift });
        return views(selector.selectViewsByIds(new Set<Id>{ shift.Id }))[0];
    }

    /**
     * Shifts for the calendar. The range may span at most 92 days and may not end before it starts.
     * @param query the date range and optional program, location, and chapter filters
     * @return one view per shift, soonest first
     */
    public List<PW_ShiftViewDto> listCalendar(PW_CalendarQueryDto query) {
        require(query?.range?.startDate != null && query.range.endDate != null, LABEL_VALIDATION);
        Date startDate = query.range.startDate;
        Date endDate = query.range.endDate;
        require(endDate >= startDate && startDate.daysBetween(endDate) < MAX_RANGE_DAYS, LABEL_VALIDATION);
        PW_ShiftGenerationCalendarSelector.CalendarFilter filter = new PW_ShiftGenerationCalendarSelector.CalendarFilter();
        filter.fromAt = Datetime.newInstance(startDate, Time.newInstance(0, 0, 0, 0));
        filter.toAt = Datetime.newInstance(endDate.addDays(1), Time.newInstance(0, 0, 0, 0));
        filter.programIds = idsOf(query.programIds);
        filter.locationIds = idsOf(query.locationIds);
        filter.chapterId = query.chapterId;
        return views(selector.selectCalendar(filter));
    }

    /**
     * Change time, place, capacity, role, or visibility for many shifts at once. People booked on a
     * shift whose time or place changed get PW_Shift_Changed; a raised People Needed, or a shift
     * made a drop-in (openEnded true), fills spots from the waitlist. openEnded false gives a
     * drop-in a limit again, which must be at least Filled.
     * @param change the shifts and what changes; empty fields stay as they are
     * @return the changed shifts as the calendar shows them
     */
    public List<PW_ShiftViewDto> updateShifts(PW_ShiftChangeDto change) {
        Set<Id> shiftIds = shiftIds(change?.shiftIds);
        require(
            isIdOf(change.locationId, PW_Location__c.SObjectType, true) &&
                isIdOf(change.roleId, PW_Role__c.SObjectType, true) &&
                isVisibility(change.visibility),
            LABEL_VALIDATION
        );
        require((change.capacity ?? 1) > 0, LABEL_VALIDATION);
        require((change.newDurationMinutes ?? 1) > 0, LABEL_ENDS_BEFORE_START);
        List<PW_Shift__c> shifts = selector.selectWithBookings(shiftIds);
        require(shifts.size() == shiftIds.size(), LABEL_VALIDATION);
        PW_ShiftGenerationCalendarChange changer = new PW_ShiftGenerationCalendarChange(change);
        List<PW_Shift__c> updates = new List<PW_Shift__c>();
        for (PW_Shift__c shift : shifts) {
            updates.add(changer.apply(shift));
        }
        updateAll(updates);
        List<PW_ShiftViewDto> changed = views(selector.selectViewsByIds(shiftIds));
        new PW_ShiftGenerationCalendarNotices().shiftsChanged(shifts, changed, changer.movedIds);
        if (!changer.raisedIds.isEmpty()) {
            PW_WaitlistServices.core().promoteNext(new List<Id>(changer.raisedIds));
        }
        return changed;
    }

    /**
     * Copy shifts to new dates, skipping copies that land on a closed date.
     * @param request the shifts, the days between copies, and how many copies
     * @return the new shifts as the calendar shows them
     */
    public List<PW_ShiftViewDto> copyShifts(PW_CopyShiftsRequestDto request) {
        Set<Id> shiftIds = shiftIds(request?.sourceShiftIds);
        require((request.offsetDays ?? 0) != 0 && (request.copies ?? 0) > 0, LABEL_VALIDATION);
        require(shiftIds.size() * request.copies <= shiftLimit(), LABEL_TOO_MANY_SHIFTS);
        List<PW_Shift__c> sources = selector.selectViewsByIds(shiftIds);
        require(sources.size() == shiftIds.size(), LABEL_VALIDATION);
        Integer reach = Math.abs(request.offsetDays * request.copies);
        PW_ShiftGenerationCalendarSelector.CalendarFilter filter = new PW_ShiftGenerationCalendarSelector.CalendarFilter();
        List<Datetime> starts = new List<Datetime>();
        for (PW_Shift__c source : sources) {
            filter.locationIds.add(placeOf(source));
            filter.programIds.add(source.PW_Role__r.PW_Program__c);
            starts.add(source.PW_Start__c);
        }
        starts.sort();
        filter.fromAt = starts[0].addDays(-reach);
        filter.toAt = starts[starts.size() - 1].addDays(reach);
        PW_ShiftGenerationCalendarCopy closed = new PW_ShiftGenerationCalendarCopy(selector.selectClosedDates(filter));
        List<PW_Shift__c> copies = new List<PW_Shift__c>();
        for (PW_Shift__c source : sources) {
            copies.addAll(closed.copiesOf(source, request));
        }
        insertAll(copies);
        return views(selector.selectViewsByIds(new Map<Id, PW_Shift__c>(copies).keySet()));
    }

    /**
     * Cancel shifts, tell everyone on them (PW_Shift_Cancelled), and offer open shifts in the same
     * role when offerAlternatives is true.
     * @param request the shifts, the reason, and whether to offer other shifts
     * @return what the cancel did
     */
    public PW_CancelOutcomeDto cancelShifts(PW_CancelShiftsRequestDto request) {
        Set<Id> shiftIds = shiftIds(request?.shiftIds);
        require((request.reason ?? '').length() <= MAX_REASON, LABEL_VALIDATION);
        PW_ShiftGenerationCalendarCancel canceller = new PW_ShiftGenerationCalendarCancel(request.reason);
        canceller.cancelShifts(selector.selectToCancel(shiftIds));
        updateAll(canceller.changes());
        Map<Id, PW_Shift__c> offered = new Map<Id, PW_Shift__c>();
        if (request.offerAlternatives == true) {
            offered = canceller.alternatives(selector);
        }
        return canceller.outcome(
            new PW_ShiftGenerationCalendarNotices().shiftsCancelled(canceller.shifts, canceller.reason, offered)
        );
    }

    /**
     * Cancel every shift and event at a location for one day and tell everyone affected
     * (PW_Location_Closed).
     * @param request the location, the day, and the reason
     * @return what the cancel did
     */
    public PW_CancelOutcomeDto cancelLocationDay(PW_CancelDayRequestDto request) {
        require(
            request != null && isIdOf(request.locationId, PW_Location__c.SObjectType, false) && request.day != null,
            LABEL_VALIDATION
        );
        require(String.isNotBlank(request.reason) && request.reason.length() <= MAX_REASON, LABEL_VALIDATION);
        PW_Location__c location = selector.selectLocation(request.locationId);
        require(location != null, LABEL_NOT_FOUND);
        Datetime fromAt = Datetime.newInstance(request.day, Time.newInstance(0, 0, 0, 0));
        Datetime toAt = Datetime.newInstance(request.day.addDays(1), Time.newInstance(0, 0, 0, 0));
        PW_ShiftGenerationCalendarCancel canceller = new PW_ShiftGenerationCalendarCancel(request.reason);
        canceller.cancelShifts(selector.selectOpenAtLocation(location.Id, fromAt, toAt));
        canceller.cancelEvents(selector.selectEventsAtLocation(location.Id, fromAt, toAt));
        updateAll(canceller.changes());
        Map<String, String> values = new Map<String, String>{
            'locationName' => location.Name,
            'closedOn' => request.day.format(),
            'reason' => canceller.reason
        };
        PW_ShiftGenerationCalendarNotices notices = new PW_ShiftGenerationCalendarNotices();
        Integer booked = notices.locationClosed(canceller.shifts, values);
        notices.toAttendees(canceller.attendeeIds, location.Id, values);
        return canceller.outcome(booked);
    }

    private static void require(Boolean ok, String labelKey) {
        if (!ok) {
            throw PW_Exception.validation(labelKey, 'Refused: ' + labelKey);
        }
    }

    private static Boolean isIdOf(Id value, SObjectType expected, Boolean optional) {
        return value == null ? optional : value.getSObjectType() == expected;
    }

    private static Boolean isVisibility(String value) {
        return String.isBlank(value) || VISIBILITIES.contains(value);
    }

    private static Set<Id> idsOf(List<Id> values) {
        Set<Id> ids = new Set<Id>(values ?? new List<Id>());
        ids.remove(null);
        return ids;
    }

    private static Set<Id> shiftIds(List<Id> values) {
        Set<Id> ids = idsOf(values);
        require(!ids.isEmpty(), LABEL_VALIDATION);
        require(ids.size() <= MAX_IDS, LABEL_TOO_MANY);
        for (Id value : ids) {
            require(value.getSObjectType() == PW_Shift__c.SObjectType, LABEL_VALIDATION);
        }
        return ids;
    }

    private static Integer shiftLimit() {
        Decimal configured = PW_Settings__mdt.getInstance('Default')?.PW_Shift_Limit__c;
        return Math.max(configured?.intValue() ?? DEFAULT_SHIFT_LIMIT, 1);
    }

    private static Id placeOf(PW_Shift__c shift) {
        return shift.PW_Location__c ?? shift.PW_Shift_Pattern__r?.PW_Location__c ?? shift.PW_Role__r?.PW_Location__c;
    }

    private static void insertAll(List<SObject> records) {
        try {
            Database.insert(records, true, AccessLevel.USER_MODE);
        } catch (DmlException error) {
            throw toPortwoodError(error);
        } catch (SecurityException error) {
            throw PW_Exception.notAuthorized(error.getMessage());
        }
    }

    private static void updateAll(List<SObject> records) {
        try {
            Database.update(records, true, AccessLevel.USER_MODE);
        } catch (DmlException error) {
            throw toPortwoodError(error);
        } catch (SecurityException error) {
            throw PW_Exception.notAuthorized(error.getMessage());
        }
    }

    private static PW_Exception toPortwoodError(DmlException error) {
        if (DENIED.contains(error.getDmlType(0))) {
            return PW_Exception.notAuthorized(error.getMessage());
        }
        return PW_Exception.validation(LABEL_VALIDATION, error.getMessage());
    }

    private static List<PW_ShiftViewDto> views(List<PW_Shift__c> shifts) {
        List<PW_ShiftViewDto> views = new List<PW_ShiftViewDto>();
        for (PW_Shift__c shift : shifts) {
            PW_ShiftViewDto view = new PW_ShiftViewDto();
            view.shiftId = shift.Id;
            view.roleId = shift.PW_Role__c;
            view.roleName = shift.PW_Role__r?.Name;
            view.programName = shift.PW_Role__r?.PW_Program__r?.Name;
            view.startsAt = shift.PW_Start__c;
            view.endsAt = shift.PW_End__c;
            view.capacity = (shift.PW_Capacity__c ?? 0).intValue();
            view.filled = (shift.PW_Filled__c ?? 0).intValue();
            view.openEnded = shift.PW_Open_Ended__c == true;
            view.openSpots = view.openEnded
                ? 0
                : shift.PW_Open_Spots__c?.intValue() ?? Math.max(0, view.capacity - view.filled);
            view.status = shift.PW_Status__c;
            view.visibility = shift.PW_Visibility__c;
            view.locationId = placeOf(shift);
            view.locationName = shift.PW_Location__r?.Name ?? shift.PW_Shift_Pattern__r?.PW_Location__r?.Name ??
                shift.PW_Role__r?.PW_Location__r?.Name;
            view.leadName = shift.PW_Lead_Contact__r?.Name ?? shift.PW_Lead_User__r?.Name;
            views.add(view);
        }
        return views;
    }
}
