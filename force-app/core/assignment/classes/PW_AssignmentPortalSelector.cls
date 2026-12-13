/**
 * What the portal may touch, read for one signed-in person: a shift the portal shows, the people
 * that person may book, their own bookings, and a shift they lead today. Reads go through PW_AssignmentPortalSystem, which works in system mode for
 * the site guest user; this class keeps those reads inside the person's scope, so a client Id never
 * reaches a booking unchecked.
 */
public inherited sharing class PW_AssignmentPortalSelector {
    private static final Integer MAX_MEMBERS = 50;
    private static final String NOT_YOUR_MEMBER = 'PW_Error_Asg_Not_Your_Member';
    private final PW_AssignmentPortalSystem data;

    /**
     * Reads through the given system-mode reader.
     * @param data the reader
     */
    public PW_AssignmentPortalSelector(PW_AssignmentPortalSystem data) {
        this.data = data;
    }

    /**
     * Reads a shift the portal shows, locked for booking.
     * @param shiftId the shift the client sent
     * @return the shift
     * @throws PW_Exception Not_Found for no shift or a missing one, Not_Authorized for an Id that
     *   is not a shift or a shift booked only through an invite
     */
    public PW_Shift__c visibleShift(Id shiftId) {
        checked(shiftId, PW_Shift__c.SObjectType);
        PW_Shift__c shift = data.shiftToBook(shiftId);
        if (shift == null) {
            throw PW_AssignmentBooking.notFound('The shift is missing');
        }
        if (visibility(shift) == 'Invite Only') {
            throw PW_Exception.notAuthorized('Invite-only shifts are booked through their invite');
        }
        return shift;
    }

    /**
     * Checks that the signed-in person may book every one of these people.
     * @param leaderId the signed-in person's Contact
     * @param contactIds the people the client sent, 1 to 50
     * @return the group each person is booked through, by Contact Id (null for no group)
     * @throws PW_Exception Validation for no people or more than 50, Asg_Not_Your_Member when any
     *   person is outside the signed-in person's groups and household
     */
    public Map<Id, Id> bookableMembers(Id leaderId, List<Id> contactIds) {
        Set<Id> asked = sized(contactIds);
        for (Id contactId : asked) {
            if (contactId?.getSObjectType() != Contact.SObjectType) {
                throw PW_Exception.validation(NOT_YOUR_MEMBER, 'A person is outside the signed-in scope');
            }
        }
        Map<Id, Id> groupOf = data.bookableBy(leaderId, asked);
        if (!groupOf.keySet().containsAll(asked)) {
            throw PW_Exception.validation(NOT_YOUR_MEMBER, 'A person is outside the signed-in scope');
        }
        return groupOf;
    }

    /**
     * Reads one booking that belongs to the signed-in person.
     * @param ownerId the signed-in person's Contact
     * @param assignmentId the booking the client sent
     * @return the booking, locked for the change
     * @throws PW_Exception Not_Found for no booking or a missing one, Not_Authorized for an Id that
     *   is not a booking or a booking of someone else
     */
    public PW_Assignment__c ownBooking(Id ownerId, Id assignmentId) {
        checked(assignmentId, PW_Assignment__c.SObjectType);
        PW_Assignment__c booking = data.bookingToCancel(assignmentId);
        if (booking == null) {
            throw PW_AssignmentBooking.notFound('The booking is missing');
        }
        if (booking.PW_Contact__c != ownerId) {
            throw PW_Exception.notAuthorized('The booking belongs to someone else');
        }
        return booking;
    }

    /**
     * Checks that the signed-in person leads this shift and that it runs today where it happens.
     * @param leadId the signed-in person's Contact
     * @param shiftId the shift the client sent
     * @throws PW_Exception Not_Found for no shift, an Id that is not a shift, or a missing one;
     *   Hrs_Not_Your_Shift for a shift someone else leads or one on another day. Not_Authorized is
     *   kept for the session itself, as the portal signs the person out on it.
     */
    public void ledToday(Id leadId, Id shiftId) {
        // An Id that is not a shift, or none, matches no shift.
        PW_Shift__c shift = data.shiftToLead(shiftId);
        if (shift == null) {
            throw PW_AssignmentBooking.notFound('The shift is missing');
        }
        if (shift.PW_Lead_Contact__c != leadId || !runsToday(shift)) {
            throw PW_Exception.validation(
                'PW_Error_Hrs_Not_Your_Shift',
                'The shift is not one this person leads today'
            );
        }
    }

    // Refuses a missing Id (Not_Found) and an Id of another kind of record (Not_Authorized).
    private static void checked(Id recordId, SObjectType kind) {
        if (recordId == null) {
            throw PW_AssignmentBooking.notFound('No record was given');
        }
        if (recordId.getSObjectType() != kind) {
            throw PW_Exception.notAuthorized('The Id is not a ' + kind);
        }
    }

    // The shift's place's time zone, else the settings' default, else GMT.
    private static String zoneOf(PW_Shift__c shift) {
        String zone = new PW_AssignmentViews.Place(shift).timeZone;
        return zone ?? PW_Settings__mdt.getInstance('Default')?.PW_Default_Time_Zone__c ?? 'GMT';
    }

    // Today, in the shift's place's time zone, falls between the day it starts and the day it ends.
    private static Boolean runsToday(PW_Shift__c shift) {
        String zone = zoneOf(shift);
        String today = Datetime.now().format('yyyy-MM-dd', zone);
        String endsAt = shift.PW_End__c.format('yyyy-MM-dd', zone);
        return shift.PW_Start__c.format('yyyy-MM-dd', zone) <= today && today <= endsAt;
    }

    private static Set<Id> sized(List<Id> contactIds) {
        if (contactIds == null || contactIds.isEmpty() || contactIds.size() > MAX_MEMBERS) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'Between 1 and 50 people are required');
        }
        return new Set<Id>(contactIds);
    }

    // Who may see a shift: its own setting, else its role's, else its program's.
    private static String visibility(PW_Shift__c shift) {
        List<String> settings = new List<String>{
            shift.PW_Visibility__c,
            shift.PW_Role__r?.PW_Visibility__c,
            shift.PW_Role__r?.PW_Program__r?.PW_Visibility__c
        };
        for (String seen : settings) {
            if (seen != null && !seen.startsWith('Same as')) {
                return seen;
            }
        }
        return null;
    }
}
