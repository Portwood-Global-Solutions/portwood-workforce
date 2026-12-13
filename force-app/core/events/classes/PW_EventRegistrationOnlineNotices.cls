/**
 * The emails the Online part of the EventRegistration service asks Messaging to send: the ticket,
 * the waitlist place, the cancel notice, and a paid seat's hold and its end
 * (score/templates/event-registration.yaml).
 */
public inherited sharing class PW_EventRegistrationOnlineNotices {
    private static final String SOURCE = 'PW_EventRegistrationOnlineNotices';
    private final List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
    private String portalBase;

    /**
     * Queues the email for a new booking: the ticket for a spot, or the waitlist place.
     * @param registration the saved registration
     * @param event the event with its Location name
     * @return this, to queue more
     */
    public PW_EventRegistrationOnlineNotices booked(PW_Registration__c registration, PW_Event__c event) {
        if (registration.PW_Status__c != PW_EventRegistrationOnlineRules.WAITLISTED) {
            return ticket(registration, event);
        }
        return add(
            'PW_Event_Waitlist_Joined',
            registration,
            new Map<String, String>{
                'eventName' => event.Name,
                'eventStart' => event.PW_Start__c?.format(),
                'position' => String.valueOf(registration.PW_Waitlist_Position__c)
            }
        );
    }

    /**
     * Queues a ticket email.
     * @param registration the registration with its QR code and party size
     * @param event the event with its Location name
     * @return this, to queue more
     */
    public PW_EventRegistrationOnlineNotices ticket(PW_Registration__c registration, PW_Event__c event) {
        return add(
            'PW_Event_Ticket',
            registration,
            new Map<String, String>{
                'eventName' => event.Name,
                'eventStart' => event.PW_Start__c?.format(),
                'locationName' => event.PW_Location__r?.Name,
                'partySize' => String.valueOf(PW_EventRegistrationOnlineUsage.partyOf(registration)),
                'ticketNumber' => registration.PW_Check_In_Ref__c,
                'ticketsLink' => base() + '#/events/tickets'
            }
        );
    }

    /**
     * Queues the cancel notice.
     * @param registration the cancelled registration with its event's name and start
     * @return this, to queue more
     */
    public PW_EventRegistrationOnlineNotices cancelled(PW_Registration__c registration) {
        return add(
            'PW_Registration_Cancelled',
            registration,
            new Map<String, String>{
                'eventName' => registration.PW_Event__r.Name,
                'eventStart' => registration.PW_Event__r.PW_Start__c?.format(),
                'eventsLink' => base() + '#/events'
            }
        );
    }

    /**
     * Queues the email for a paid seat held from the waitlist, with the payment deadline.
     * @param registration the held registration with its Hold Expires
     * @param event the event
     * @return this, to queue more
     */
    public PW_EventRegistrationOnlineNotices seatHeld(PW_Registration__c registration, PW_Event__c event) {
        return add(
            'PW_Event_Seat_Held',
            registration,
            new Map<String, String>{
                'eventName' => event.Name,
                'eventStart' => event.PW_Start__c?.format(),
                'holdUntil' => registration.PW_Hold_Expires__c?.format()
            }
        );
    }

    /**
     * Queues the email for a held seat that was not paid in time and went to the next person.
     * @param registration the released registration
     * @param event the event
     * @return this, to queue more
     */
    public PW_EventRegistrationOnlineNotices holdExpired(PW_Registration__c registration, PW_Event__c event) {
        return add(
            'PW_Event_Hold_Expired',
            registration,
            new Map<String, String>{ 'eventName' => event.Name, 'eventStart' => event.PW_Start__c?.format() }
        );
    }

    /**
     * Hands the queued emails to Messaging. Email never undoes a booking: a send Messaging refuses
     * is logged for staff, and the booking stands.
     */
    public void send() {
        if (sends.isEmpty()) {
            return;
        }
        try {
            PW_MessagingServices.sends().sendTemplated(sends);
        } catch (PW_Exception error) {
            PW_ErrorLog.log(SOURCE, error);
        }
    }

    private PW_EventRegistrationOnlineNotices add(
        String templateKey,
        PW_Registration__c registration,
        Map<String, String> mergeValues
    ) {
        PW_TemplatedSendDto send = new PW_TemplatedSendDto();
        send.templateKey = templateKey;
        send.contactId = registration.PW_Registrant__c;
        send.relatedRecordId = registration.Id;
        send.mergeValues = mergeValues;
        sends.add(send);
        return this;
    }

    // The portal's address, read once per set of emails.
    private String base() {
        if (portalBase == null) {
            String address = PW_PortalAddress.baseUrl();
            portalBase = String.isBlank(address) ? '' : address.removeEnd('/') + '/';
        }
        return portalBase;
    }
}
