/**
 * What the portal may book, read for one signed-in person: a shift the portal shows, and the people
 * that person may book. Reads go through PW_AssignmentPortalSystem, which works in system mode for
 * the site guest user; this class keeps those reads inside the person's scope, so a client Id never
 * reaches a booking unchecked.
 */
public inherited sharing class PW_AssignmentPortalSelector {
    private static final Integer MAX_MEMBERS = 50;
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
        if (shiftId == null) {
            throw PW_AssignmentBooking.notFound('No shift was given');
        }
        if (shiftId.getSObjectType() != PW_Shift__c.SObjectType) {
            throw PW_Exception.notAuthorized('The Id is not a shift');
        }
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
                throw notYourMember();
            }
        }
        Map<Id, Id> groupOf = data.bookableBy(leaderId, asked);
        if (!groupOf.keySet().containsAll(asked)) {
            throw notYourMember();
        }
        return groupOf;
    }

    private static Set<Id> sized(List<Id> contactIds) {
        if (contactIds == null || contactIds.isEmpty() || contactIds.size() > MAX_MEMBERS) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'Between 1 and 50 people are required');
        }
        return new Set<Id>(contactIds);
    }

    // Who may see a shift: its own setting, else its role's, else its program's.
    private static String visibility(PW_Shift__c shift) {
        String seen = shift.PW_Visibility__c;
        if (seen == null || seen == 'Same as Role') {
            seen = shift.PW_Role__r?.PW_Visibility__c;
        }
        if (seen == null || seen == 'Same as Program') {
            seen = shift.PW_Role__r?.PW_Program__r?.PW_Visibility__c;
        }
        return seen;
    }

    private static PW_Exception notYourMember() {
        return PW_Exception.validation('PW_Error_Asg_Not_Your_Member', 'A person is outside the signed-in scope');
    }
}
