/**
 * The Openings part of the ShiftGeneration service: the open shifts anyone can see on the
 * portal's Sign Up for Shifts page, before or after signing in (SHF-007).
 *
 * The rules: Status Open with spots left, starting in the future, in an Active program, with
 * visibility that resolves to Public (Same as Role follows the role, and the role's Same as Program
 * follows the program). A blank range means the next 60 days. At most 200 rows, soonest first.
 * The answer is OpenShiftView DTOs only: role, program, place, event, times, and spots left.
 */
public with sharing class PW_ShiftGenerationOpeningsService implements PW_IShiftGenerationOpeningsService {
    /** Days ahead a blank range covers. */
    public static final Integer DEFAULT_DAYS = 60;
    /** The longest range one call may ask for, in days. */
    public static final Integer MAX_DAYS = 366;
    /** The most program or chapter Ids one call may name. */
    public static final Integer MAX_IDS = 50;

    /**
     * Open shifts for the portal's Sign Up for Shifts page, soonest first.
     * @param query the dates, programs, and chapters to list; blank means the next 60 days everywhere
     * @return at most 200 open shifts
     */
    public List<PW_OpenShiftViewDto> listOpenShifts(PW_OpenShiftQueryDto query) {
        PW_OpenShiftQueryDto asked = query == null ? new PW_OpenShiftQueryDto() : query;
        PW_ShiftGenerationOpeningsSelector.Filter filter = window(asked.range);
        filter.programIds = checkedIds(asked.programIds);
        filter.chapterIds = checkedIds(asked.chapterIds);
        List<PW_OpenShiftViewDto> views = new List<PW_OpenShiftViewDto>();
        for (PW_Shift__c shift : new PW_ShiftGenerationOpeningsSystem().selectOpenPublic(filter)) {
            views.add(toView(shift));
        }
        return views;
    }

    // The start window: whole days from the range (or the next 60 days), never before now.
    private static PW_ShiftGenerationOpeningsSelector.Filter window(PW_DateRangeDto range) {
        Date firstDay = Date.today();
        Date lastDay = firstDay.addDays(DEFAULT_DAYS);
        if (range != null) {
            firstDay = range.startDate;
            lastDay = range.endDate;
            if (!isValidRange(firstDay, lastDay)) {
                throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'The date range is not valid');
            }
        }
        Time midnight = Time.newInstance(0, 0, 0, 0);
        Datetime now = Datetime.now();
        Datetime fromTime = Datetime.newInstance(firstDay, midnight);
        PW_ShiftGenerationOpeningsSelector.Filter filter = new PW_ShiftGenerationOpeningsSelector.Filter();
        filter.fromTime = fromTime > now ? fromTime : now;
        filter.toTime = Datetime.newInstance(lastDay.addDays(1), midnight);
        return filter;
    }

    private static Boolean isValidRange(Date firstDay, Date lastDay) {
        return firstDay != null && lastDay != null && lastDay >= firstDay && firstDay.daysBetween(lastDay) <= MAX_DAYS;
    }

    private static Set<Id> checkedIds(List<Id> ids) {
        Set<Id> kept = new Set<Id>();
        if (ids == null) {
            return kept;
        }
        if (ids.size() > MAX_IDS) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'Too many program or chapter Ids');
        }
        kept.addAll(ids);
        kept.remove(null);
        return kept;
    }

    private static PW_OpenShiftViewDto toView(PW_Shift__c shift) {
        PW_OpenShiftViewDto view = new PW_OpenShiftViewDto();
        view.shiftId = shift.Id;
        view.roleName = shift.PW_Role__r.Name;
        view.programName = shift.PW_Role__r.PW_Program__r.Name;
        view.startsAt = shift.PW_Start__c;
        view.endsAt = shift.PW_End__c;
        view.locationName = placeOf(shift);
        view.eventName = shift.PW_Event__r?.Name;
        // Blank for an Open-Ended (drop-in) shift, which has no limit.
        view.spotsLeft = shift.PW_Open_Spots__c?.intValue();
        return view;
    }

    // The shift's own place, else its role's, else its program's default place.
    private static String placeOf(PW_Shift__c shift) {
        if (shift.PW_Location__r != null) {
            return shift.PW_Location__r.Name;
        }
        if (shift.PW_Role__r.PW_Location__r != null) {
            return shift.PW_Role__r.PW_Location__r.Name;
        }
        return shift.PW_Role__r.PW_Program__r.PW_Default_Location__r?.Name;
    }
}
