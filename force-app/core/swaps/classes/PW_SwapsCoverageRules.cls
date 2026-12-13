/**
 * The input rules and small sums of coverage requests, for PW_SwapsCoverageService.
 */
public inherited sharing class PW_SwapsCoverageRules {
    private static final Integer MAX_SPOTS = 9999;
    private static final Integer MAX_REASON = 1000;
    private static final Integer MAX_RANGE_DAYS = 366;

    /**
     * Refuses a request with no shift, 1 to 9999 spots, or a reason over 1000 characters.
     * @param request the request
     */
    public static void check(PW_CoverageRequestInputDto request) {
        Boolean bad =
            request?.shiftId == null ||
            request.spotsNeeded == null ||
            request.spotsNeeded < 1 ||
            request.spotsNeeded > MAX_SPOTS ||
            (request.reason != null &&
            request.reason.length() > MAX_REASON);
        if (bad) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'A shift and 1 to 9999 spots are needed');
        }
    }

    /**
     * The shift-start window for a date range: whole days, at most 366, never backwards.
     * @param range the range, or null
     * @return the start and the moment to stop before, or two nulls for no range
     */
    public static List<Datetime> window(PW_DateRangeDto range) {
        if (range == null || (range.startDate == null && range.endDate == null)) {
            return new List<Datetime>{ null, null };
        }
        Boolean bad = range.startDate == null || range.endDate == null || range.endDate < range.startDate;
        if (bad || range.startDate.daysBetween(range.endDate) > MAX_RANGE_DAYS) {
            throw PW_Exception.validation(
                PW_Exception.LABEL_VALIDATION,
                'A range needs a start and an end, up to 366 days'
            );
        }
        Time midnight = Time.newInstance(0, 0, 0, 0);
        return new List<Datetime>{
            Datetime.newInstance(range.startDate, midnight),
            Datetime.newInstance(range.endDate.addDays(1), midnight)
        };
    }

    /**
     * How many of the asked-for spots are filled: all once Filled, else those the shift no longer needs.
     * @param request the coverage request
     * @param shift its shift, with Open Spots
     * @return the filled spots
     */
    public static Integer spotsFilled(PW_Coverage_Request__c request, PW_Shift__c shift) {
        Integer needed = request.PW_Spots_Needed__c == null ? 0 : request.PW_Spots_Needed__c.intValue();
        if (request.PW_Status__c == 'Filled') {
            return needed;
        }
        Integer open = shift.PW_Open_Spots__c == null ? needed : shift.PW_Open_Spots__c.intValue();
        return Math.max(0, Math.min(needed, needed - open));
    }
}
