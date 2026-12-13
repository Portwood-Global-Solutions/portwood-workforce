/**
 * The Calendar part of the ShiftGeneration service (score/contracts/shift-generation.yaml):
 * one-off shifts, the calendar, bulk edit, copy, and cancel. Runs in user mode as the signed-in
 * staff user; every query is in PW_ShiftGenerationCalendarSelector.
 */
public with sharing class PW_ShiftGenerationCalendarService implements PW_IShiftGenerationCalendarService {
    private static final String LABEL_ENDS_BEFORE_START = 'PW_Error_Shf_Ends_Before_Start';
    private static final String DEFAULT_VISIBILITY = 'Same as Role';
    private static final String STATUS_OPEN = 'Open';
    private static final Checks CHECKS = new Checks();
    private static final Saves SAVES = new Saves();
    private static final Views VIEWS = new Views();

    private final PW_ShiftGenerationCalendarSelector selector;

    /**
     * Builds the service. Touches no data.
     */
    public PW_ShiftGenerationCalendarService() {
        this.selector = new PW_ShiftGenerationCalendarSelector();
    }

    /**
     * Make one shift by hand.
     * @param draft the shift's role, times, people needed, and optional place, event, and lead
     * @return the saved shift as the calendar shows it
     */
    public PW_ShiftViewDto createShift(PW_ShiftDraftDto draft) {
        CHECKS.draft(draft);
        PW_Shift__c shift = new PW_Shift__c(
            PW_Role__c = draft.roleId,
            PW_Event__c = draft.eventId,
            PW_Start__c = draft.startsAt,
            PW_End__c = draft.endsAt,
            PW_Capacity__c = draft.capacity,
            PW_Location__c = draft.locationId,
            PW_Visibility__c = String.isBlank(draft.visibility) ? DEFAULT_VISIBILITY : draft.visibility,
            PW_Lead_Contact__c = draft.leadContactId,
            PW_Status__c = STATUS_OPEN
        );
        SAVES.insertAll(new List<PW_Shift__c>{ shift });
        return VIEWS.of(selector.selectViewsByIds(new Set<Id>{ shift.Id }))[0];
    }

    /**
     * Shifts for the calendar. The range may span at most 92 days and may not end before it starts.
     * @param query the date range and optional program, location, and chapter filters
     * @return one view per shift, soonest first
     */
    public List<PW_ShiftViewDto> listCalendar(PW_CalendarQueryDto query) {
        return VIEWS.of(selector.selectCalendar(CHECKS.calendar(query)));
    }

    /**
     * Not built yet: change many shifts at once.
     * @param change the shifts and what changes
     * @return never returns yet
     */
    public List<PW_ShiftViewDto> updateShifts(PW_ShiftChangeDto change) {
        throw PW_ContractSupport.notImplemented('ShiftGeneration.updateShifts');
    }

    /**
     * Not built yet: copy shifts to new dates.
     * @param request the shifts, the offset, and how many copies
     * @return never returns yet
     */
    public List<PW_ShiftViewDto> copyShifts(PW_CopyShiftsRequestDto request) {
        throw PW_ContractSupport.notImplemented('ShiftGeneration.copyShifts');
    }

    /**
     * Not built yet: cancel shifts and tell everyone on them.
     * @param request the shifts and the reason
     * @return never returns yet
     */
    public PW_CancelOutcomeDto cancelShifts(PW_CancelShiftsRequestDto request) {
        throw PW_ContractSupport.notImplemented('ShiftGeneration.cancelShifts');
    }

    /**
     * Not built yet: cancel every shift and event at a location for one day.
     * @param request the location, the day, and the reason
     * @return never returns yet
     */
    public PW_CancelOutcomeDto cancelLocationDay(PW_CancelDayRequestDto request) {
        throw PW_ContractSupport.notImplemented('ShiftGeneration.cancelLocationDay');
    }

    /**
     * Input checks. Each throws a labeled PW_Exception when the input cannot be used.
     */
    private class Checks {
        private final Set<String> visibilities = new Set<String>{
            'Same as Role',
            'Public',
            'Volunteers Only',
            'Invite Only'
        };
        private final Integer maxRangeDays = 92;

        /**
         * Checks a hand-made shift.
         * @param draft the shift draft
         */
        public void draft(PW_ShiftDraftDto draft) {
            if (draft == null || !hasValidIds(draft) || !hasValidValues(draft)) {
                throw PW_Exception.validation(
                    PW_Exception.LABEL_VALIDATION,
                    'The shift draft is incomplete or invalid'
                );
            }
            if (draft.endsAt <= draft.startsAt) {
                throw PW_Exception.validation(LABEL_ENDS_BEFORE_START, 'The shift ends before it starts');
            }
        }

        private Boolean hasValidIds(PW_ShiftDraftDto draft) {
            return isIdOf(draft.roleId, PW_Role__c.SObjectType, false) &&
                isIdOf(draft.eventId, PW_Event__c.SObjectType, true) &&
                isIdOf(draft.locationId, PW_Location__c.SObjectType, true) &&
                isIdOf(draft.leadContactId, Contact.SObjectType, true);
        }

        private Boolean hasValidValues(PW_ShiftDraftDto draft) {
            Boolean visibilityOk = String.isBlank(draft.visibility) || visibilities.contains(draft.visibility);
            return draft.startsAt != null &&
                draft.endsAt != null &&
                draft.capacity != null &&
                draft.capacity > 0 &&
                visibilityOk;
        }

        private Boolean isIdOf(Id value, SObjectType expected, Boolean optional) {
            return value == null ? optional : value.getSObjectType() == expected;
        }

        /**
         * Checks a calendar query and turns it into the selector's filter.
         * @param query the calendar query
         * @return the window and filters to query
         */
        public PW_ShiftGenerationCalendarSelector.CalendarFilter calendar(PW_CalendarQueryDto query) {
            if (query == null || query.range == null || query.range.startDate == null || query.range.endDate == null) {
                throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'The calendar needs a start and end date');
            }
            Date startDate = query.range.startDate;
            Date endDate = query.range.endDate;
            if (endDate < startDate || startDate.daysBetween(endDate) >= maxRangeDays) {
                throw PW_Exception.validation(
                    PW_Exception.LABEL_VALIDATION,
                    'The calendar range is backwards or too long'
                );
            }
            PW_ShiftGenerationCalendarSelector.CalendarFilter filter = new PW_ShiftGenerationCalendarSelector.CalendarFilter();
            filter.fromAt = Datetime.newInstance(startDate, Time.newInstance(0, 0, 0, 0));
            filter.toAt = Datetime.newInstance(endDate.addDays(1), Time.newInstance(0, 0, 0, 0));
            filter.programIds = idsOf(query.programIds);
            filter.locationIds = idsOf(query.locationIds);
            filter.chapterId = query.chapterId;
            return filter;
        }

        private Set<Id> idsOf(List<Id> values) {
            Set<Id> ids = new Set<Id>();
            if (values != null) {
                ids.addAll(values);
                ids.remove(null);
            }
            return ids;
        }
    }

    /**
     * Saves records in user mode and turns save failures into labeled errors.
     */
    private inherited sharing class Saves {
        /**
         * Inserts records in user mode, all or none.
         * @param records the records to insert
         */
        public void insertAll(List<SObject> records) {
            try {
                Database.insert(records, true, AccessLevel.USER_MODE);
            } catch (DmlException error) {
                throw toPortwoodError(error);
            } catch (SecurityException error) {
                throw PW_Exception.notAuthorized(error.getMessage());
            }
        }

        private PW_Exception toPortwoodError(DmlException error) {
            StatusCode code = error.getDmlType(0);
            if (
                code == StatusCode.INSUFFICIENT_ACCESS_OR_READONLY ||
                code == StatusCode.INSUFFICIENT_ACCESS_ON_CROSS_REFERENCE_ENTITY ||
                code == StatusCode.CANNOT_INSERT_UPDATE_ACTIVATE_ENTITY
            ) {
                return PW_Exception.notAuthorized(error.getMessage());
            }
            return PW_Exception.validation(PW_Exception.LABEL_VALIDATION, error.getMessage());
        }
    }

    /**
     * Turns shifts read by the selector into the views the calendar shows.
     */
    private class Views {
        /**
         * Builds one view per shift.
         * @param shifts shifts with the selector's view fields
         * @return the views, in the same order
         */
        public List<PW_ShiftViewDto> of(List<PW_Shift__c> shifts) {
            List<PW_ShiftViewDto> views = new List<PW_ShiftViewDto>();
            for (PW_Shift__c shift : shifts) {
                views.add(toView(shift));
            }
            return views;
        }

        private PW_ShiftViewDto toView(PW_Shift__c shift) {
            PW_ShiftViewDto view = new PW_ShiftViewDto();
            view.shiftId = shift.Id;
            view.roleId = shift.PW_Role__c;
            view.roleName = shift.PW_Role__r?.Name;
            view.programName = shift.PW_Role__r?.PW_Program__r?.Name;
            view.startsAt = shift.PW_Start__c;
            view.endsAt = shift.PW_End__c;
            view.capacity = toInteger(shift.PW_Capacity__c);
            view.filled = toInteger(shift.PW_Filled__c);
            view.openSpots = shift.PW_Open_Spots__c == null
                ? Math.max(0, view.capacity - view.filled)
                : shift.PW_Open_Spots__c.intValue();
            view.status = shift.PW_Status__c;
            view.visibility = shift.PW_Visibility__c;
            view.locationName = shift.PW_Location__c != null
                ? shift.PW_Location__r?.Name
                : shift.PW_Role__r?.PW_Location__r?.Name;
            view.leadName = shift.PW_Lead_Contact__c != null
                ? shift.PW_Lead_Contact__r?.Name
                : shift.PW_Lead_User__r?.Name;
            return view;
        }

        private Integer toInteger(Decimal value) {
            return value == null ? 0 : value.intValue();
        }
    }
}
