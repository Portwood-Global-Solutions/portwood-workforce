/**
 * Cancels bookings in system mode, for callers that have already proven who is asking.
 *
 * Why without sharing and system mode: a volunteer can cancel from the one-click link in an email
 * (MSG-003's applyOneClick). That request runs as the site guest user, who by design holds no
 * object or field access and no sharing (CLAUDE.md, guest-safe endpoints), so the staff cancel,
 * which runs in user mode, would see nothing. This class takes no identity of its own: its caller
 * must already have proven that the person may cancel exactly these bookings, as applyOneClick
 * does by checking the one-click digest, which names the booking, before it calls here. Never call
 * it with Ids taken as sent by a client. The steps are the staff cancel's, shared through
 * PW_AssignmentBooking.Cancellation: the status change, the PW_Booking_Cancelled email, the
 * Assignment Changed event, and the waitlist fill (at most 50 shifts a promoteNext call), queued
 * as PW_AssignmentNotices.NoticeJob. That job runs as whoever queued it, the guest included; the
 * Messaging and Waitlist routes it calls run in system mode for that reason. Values always go in
 * bind variables, and only results go back, never records.
 */
public without sharing class PW_AssignmentSystem {
    /**
     * Cancels bookings, emails the people when asked, and hands the open spots to the waitlist
     * after the cancel commits. Bookings already cancelled or finished are returned unchanged.
     * @param request the bookings (1 to 200), the reason (up to 255 characters), and Email or None
     * @return one result per booking
     * @throws PW_Exception PW_Error_Validation for a bad request; PW_Error_Not_Found when a
     *         booking is missing or an Id is not a booking
     */
    public static List<PW_AssignmentResultDto> cancelAsSystem(PW_CancelRequestDto request) {
        Set<Id> ids = PW_AssignmentChecks.cancel(request);
        // An Id that is not an Assignment matches no row, so it counts as missing.
        List<PW_Assignment__c> rows = [
            SELECT
                Id,
                PW_Status__c,
                PW_Contact__c,
                PW_Waitlist_Position__c,
                PW_Shift__c,
                PW_Shift__r.PW_Start__c,
                PW_Shift__r.Name,
                PW_Shift__r.PW_Role__r.PW_Location__r.PW_Time_Zone__c,
                PW_Shift__r.PW_Role__r.PW_Location__r.Name,
                PW_Shift__r.PW_Location__r.PW_Time_Zone__c,
                PW_Shift__r.PW_Location__r.Name
            FROM PW_Assignment__c
            WHERE Id IN :ids
            WITH SYSTEM_MODE
            FOR UPDATE
        ];
        if (rows.size() != ids.size()) {
            throw PW_AssignmentBooking.notFound('An assignment in the request is missing');
        }
        PW_AssignmentBooking.Cancellation cancel = new PW_AssignmentBooking.Cancellation(rows, request);
        Database.update(cancel.changes, AccessLevel.SYSTEM_MODE);
        return cancel.finish();
    }
}
