/**
 * The booking rules for the Online part of the EventRegistration service: who may book which
 * event, ticket, and session, when the event is full, and when a booking joins the waitlist.
 */
public inherited sharing class PW_EventRegistrationOnlineRules {
    /** The Event Status of events people can see and book. */
    public static final String PUBLISHED = 'Published';
    /** The Who Can See It value of events shown to everyone. */
    public static final String PUBLIC_VISIBILITY = 'Public';
    /** The Who Can See It value of events only invited people can book. */
    public static final String INVITE_ONLY = 'Invite Only';
    /** Registration Status: holds a spot. */
    public static final String REGISTERED = 'Registered';
    /** Registration Status: waits in line. */
    public static final String WAITLISTED = 'Waitlisted';
    /** Registration Status: cancelled. */
    public static final String CANCELLED = 'Cancelled';
    /** Payment Status of a booking that owes money. */
    public static final String PENDING = 'Pending';
    /** Payment Status of a free booking. */
    public static final String NOT_NEEDED = 'Not Needed';

    /** The refusal for an event or ticket that takes no sign-ups now. */
    public static final String LABEL_CLOSED = 'PW_Error_Evt_Registration_Closed';
    private static final String LABEL_SOLD_OUT = 'PW_Error_Evt_Sold_Out';
    private static final String LABEL_NOT_FOUND = 'PW_Error_Not_Found';
    private static final String TICKET_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

    /**
     * Portwood Settings, the Default record.
     * @return the settings, or null when the record is missing
     */
    public static PW_Settings__mdt settings() {
        return PW_Settings__mdt.getInstance('Default');
    }

    /**
     * Whether everyone may see the event: published, on the portal, and Public.
     * @param event the event
     * @return true when the public pages may show it
     */
    public static Boolean isShownToEveryone(PW_Event__c event) {
        return event.PW_Status__c == PUBLISHED &&
            event.PW_Show_On_Portal__c &&
            event.PW_Visibility__c == PUBLIC_VISIBILITY;
    }

    /**
     * The event, when it is published and taking sign-ups now.
     * @param events the event read by Id, or nothing when it does not exist
     * @return the event
     */
    public static PW_Event__c requireOpen(List<PW_Event__c> events) {
        if (
            events.isEmpty() ||
            events[0].PW_Status__c != PUBLISHED ||
            !isWithin(events[0].PW_Registration_Opens__c, events[0].PW_Registration_Closes__c)
        ) {
            throw PW_Exception.validation(LABEL_CLOSED, 'The event is not taking sign-ups');
        }
        if (events[0].PW_End__c != null && events[0].PW_End__c <= Datetime.now()) {
            throw PW_Exception.validation(LABEL_CLOSED, 'The event is over');
        }
        return events[0];
    }

    /**
     * Refuses a signed-in booking on an event the person may not book on the portal: one hidden
     * from the portal, or an Invite Only event with no Invite for them.
     * @param event the open event
     * @param contactId the resolved identity's Contact
     */
    public static void requireMayBook(PW_Event__c event, Id contactId) {
        if (event.PW_Visibility__c == INVITE_ONLY && !PW_EventRegistrationOnlineSystem.isInvited(event.Id, contactId)) {
            throw new PW_Exception('The event is invite only').withLabelKey(LABEL_NOT_FOUND);
        }
        if (!event.PW_Show_On_Portal__c) {
            throw PW_Exception.validation(LABEL_CLOSED, 'The event is not on the portal');
        }
    }

    /**
     * Refuses a public booking on an event that is not shown to everyone.
     * @param event the open event
     */
    public static void requirePublic(PW_Event__c event) {
        if (!isShownToEveryone(event)) {
            throw PW_Exception.validation(LABEL_CLOSED, 'The event does not take public bookings');
        }
    }

    /**
     * Checks a checked request against the event and builds the booking: a spot, or a waitlist
     * place when the event or a ticket is full and the person asked for the waitlist.
     * @param event the open event with its Ticket Types and Sessions
     * @param request the checked request
     * @param usage what the event already uses
     * @return the booking, not yet saved
     */
    public static PW_EventRegistrationOnlineBooking plan(
        PW_Event__c event,
        PW_RegistrationRequestDto request,
        PW_EventRegistrationOnlineUsage usage
    ) {
        PW_EventRegistrationOnlineDemand demand = new PW_EventRegistrationOnlineDemand(event, request);
        demand.requireSessionRoom(usage);
        PW_EventRegistrationOnlineBooking booking = new PW_EventRegistrationOnlineBooking(event.Id, request);
        booking.registration.PW_Amount_Due__c = demand.amountDue;
        if (demand.fits(usage, event)) {
            booking.registration.PW_Status__c = REGISTERED;
            booking.registration.PW_Check_In_Ref__c = newTicketCode();
            booking.registration.PW_Payment_Status__c = demand.amountDue > 0 ? PENDING : NOT_NEEDED;
        } else if (request.joinWaitlist == true && waitlistOpen(event)) {
            booking.registration.PW_Status__c = WAITLISTED;
            booking.registration.PW_Waitlist_Position__c = usage.lastPlace(event.Id) + 1;
        } else {
            throw PW_Exception.validation(LABEL_SOLD_OUT, 'The event or ticket is full');
        }
        return booking;
    }

    /**
     * A new ticket code: 8 letters and digits that are easy to read aloud.
     * @return the code
     */
    public static String newTicketCode() {
        String code = '';
        for (Integer i = 0; i < 8; i++) {
            Integer index = Math.mod(Math.abs(Crypto.getRandomInteger()), TICKET_ALPHABET.length());
            code += TICKET_ALPHABET.substring(index, index + 1);
        }
        return code;
    }

    /**
     * Whether now is inside a window.
     * @param opens the start, or null for no start
     * @param closes the end, or null for no end
     * @return true when now is on or after opens and before closes
     */
    public static Boolean isWithin(Datetime opens, Datetime closes) {
        Datetime now = Datetime.now();
        return (opens == null || opens <= now) && (closes == null || closes > now);
    }

    private static Boolean waitlistOpen(PW_Event__c event) {
        PW_Settings__mdt current = settings();
        return event.PW_Waitlist_Enabled__c && (current == null || current.PW_Waitlist_Enabled__c);
    }
}
