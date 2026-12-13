/**
 * Checks the shape of each Assignment request before any query runs, with the labeled errors the
 * contract names: PW_Error_Validation for a missing or malformed input and PW_Error_Too_Many for a
 * list over 200 items.
 */
public inherited sharing class PW_AssignmentChecks {
    private static final Integer MAX_ITEMS = 200;

    /**
     * Checks an assign request.
     * @param request the request
     * @return the people, without blanks or repeats
     */
    public static Set<Id> assign(PW_AssignRequestDto request) {
        if (request == null || request.shiftId == null || request.contactIds == null) {
            throw invalid('A shift and the people are required');
        }
        size(request.contactIds.size());
        notify(request.notify);
        length(request.overrideReason);
        return ids(request.contactIds);
    }

    /**
     * Checks a cancel request.
     * @param request the request
     * @return the bookings, without blanks or repeats
     */
    public static Set<Id> cancel(PW_CancelRequestDto request) {
        if (request == null || request.assignmentIds == null) {
            throw invalid('The assignments are required');
        }
        size(request.assignmentIds.size());
        notify(request.notify);
        length(request.reason);
        return ids(request.assignmentIds);
    }

    /**
     * Checks a schedule request.
     * @param contactId the person
     * @param range the date range
     */
    public static void schedule(Id contactId, PW_DateRangeDto range) {
        Boolean complete = contactId != null && range != null && range.startDate != null && range.endDate != null;
        if (!complete || range.endDate < range.startDate) {
            throw invalid('A person and a date range that ends on or after it starts are required');
        }
    }

    /**
     * Refuses an empty list or one over 200 items.
     * @param size the list size
     */
    public static void size(Integer size) {
        if (size == 0) {
            throw invalid('The list is empty');
        }
        if (size > MAX_ITEMS) {
            throw PW_Exception.validation(PW_AssignmentBooking.TOO_MANY, 'More than ' + MAX_ITEMS + ' items');
        }
    }

    private static void notify(String notify) {
        if (notify != PW_AssignmentBooking.NOTIFY_EMAIL && notify != 'None') {
            throw invalid('Notify must be Email or None');
        }
    }

    private static void length(String text) {
        if (text != null && text.length() > 255) {
            throw invalid('Text is over 255 characters');
        }
    }

    private static Set<Id> ids(List<Id> values) {
        Set<Id> unique = new Set<Id>(values);
        unique.remove(null);
        if (unique.isEmpty()) {
            throw invalid('No Ids were given');
        }
        return unique;
    }

    private static PW_Exception invalid(String detail) {
        return PW_Exception.validation(PW_Exception.LABEL_VALIDATION, detail);
    }
}
