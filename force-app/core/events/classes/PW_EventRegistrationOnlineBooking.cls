/**
 * A booking not yet saved: its Registration and the Attendees in it. The first Attendee is the
 * person who booked; the others are their guests.
 */
public inherited sharing class PW_EventRegistrationOnlineBooking {
    /** The Registration to save. */
    public PW_Registration__c registration { get; private set; }
    /** The Attendees to save after it. */
    public List<PW_Attendee__c> attendees { get; private set; }

    /**
     * Builds the records for a checked request.
     * @param eventId the event booked
     * @param request the checked request
     */
    public PW_EventRegistrationOnlineBooking(Id eventId, PW_RegistrationRequestDto request) {
        registration = new PW_Registration__c(
            PW_Event__c = eventId,
            PW_Ticket_Type__c = request.attendees[0].ticketTypeId,
            PW_Party_Size__c = request.attendees.size(),
            PW_Registered_On__c = Datetime.now(),
            PW_Source__c = 'Portal',
            PW_Payment_Status__c = PW_EventRegistrationOnlineRules.NOT_NEEDED
        );
        attendees = new List<PW_Attendee__c>();
        for (PW_AttendeeInputDto person : request.attendees) {
            attendees.add(
                new PW_Attendee__c(
                    PW_Ticket_Type__c = person.ticketTypeId,
                    PW_Guest_Name__c = (person.firstName.trim() + ' ' + person.lastName.trim()).left(120),
                    PW_Session_Choices__c = person.sessionIds == null ? null : String.join(person.sessionIds, ',')
                )
            );
        }
    }

    /**
     * Ties the booking to the person who made it, who is also its first attendee.
     * @param contactId the person's Contact
     */
    public void setRegistrant(Id contactId) {
        registration.PW_Registrant__c = contactId;
        attendees[0].PW_Contact__c = contactId;
        attendees[0].PW_Guest_Name__c = null;
    }

    /**
     * Whether the booking holds a spot that still has to be paid for.
     * @return true when the payments slot must be asked for a checkout
     */
    public Boolean needsCheckout() {
        return registration.PW_Payment_Status__c == PW_EventRegistrationOnlineRules.PENDING;
    }
}
