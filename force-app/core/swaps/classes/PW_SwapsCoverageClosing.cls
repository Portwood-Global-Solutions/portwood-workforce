/**
 * When a due coverage request stops sending waves (SWP-006): its shift was cancelled (Cancelled),
 * has started or is completed (Expired), or has no open spots left (Filled, with Filled By the
 * newest person who booked after the request was made).
 */
public inherited sharing class PW_SwapsCoverageClosing {
    private static final String CANCELLED = 'Cancelled';
    private static final String EXPIRED = 'Expired';
    private static final String FILLED = 'Filled';

    /**
     * Closes a request whose shift no longer needs cover.
     * @param request the request, with its shift
     * @param bookings everyone on the batch's shifts who has not cancelled, newest first
     * @param asOf the time to judge against
     * @return the change to save, or null when the request still needs its next wave
     */
    public static PW_Coverage_Request__c close(
        PW_Coverage_Request__c request,
        List<PW_Assignment__c> bookings,
        Datetime asOf
    ) {
        String status = statusFor(request.PW_Shift__r, asOf);
        if (status == null) {
            return null;
        }
        PW_Coverage_Request__c change = new PW_Coverage_Request__c(Id = request.Id, PW_Status__c = status);
        if (status == FILLED) {
            change.PW_Filled_By__c = newestBooker(request, bookings);
        }
        return change;
    }

    private static String statusFor(PW_Shift__c shift, Datetime asOf) {
        String status;
        if (shift.PW_Status__c == CANCELLED) {
            status = CANCELLED;
        } else if (shift.PW_Status__c == 'Completed' || shift.PW_Start__c == null || shift.PW_Start__c <= asOf) {
            status = EXPIRED;
        } else if (shift.PW_Status__c == 'Full' || (shift.PW_Open_Spots__c != null && shift.PW_Open_Spots__c <= 0)) {
            status = FILLED;
        }
        return status;
    }

    private static Id newestBooker(PW_Coverage_Request__c request, List<PW_Assignment__c> bookings) {
        for (PW_Assignment__c booking : bookings) {
            if (booking.PW_Shift__c == request.PW_Shift__c && booking.CreatedDate >= request.CreatedDate) {
                return booking.PW_Contact__c;
            }
        }
        return null;
    }
}
