/**
 * What one booking asks of an event: the ticket and sessions of each person, and the money due.
 * Building it checks each ticket and session belongs to the event and may be picked.
 */
public inherited sharing class PW_EventRegistrationOnlineDemand {
    private static final String LABEL_TOO_YOUNG = 'PW_Error_Evt_Too_Young';
    private static final String LABEL_SESSION_FULL = 'PW_Error_Evt_Session_Full';
    private static final Integer ADULT_AGE = 18;

    private final Map<Id, PW_Ticket_Type__c> tickets;
    private final Map<Id, PW_Event_Session__c> sessions;
    private final Map<Id, Integer> ticketsWanted = new Map<Id, Integer>();
    private final Map<Id, Integer> sessionsWanted = new Map<Id, Integer>();
    private final Integer party;
    /** The total price of the tickets. */
    public Decimal amountDue { get; private set; }

    /**
     * Reads and checks a booking against the event.
     * @param event the event with its Ticket Types and Sessions
     * @param request the checked request
     */
    public PW_EventRegistrationOnlineDemand(PW_Event__c event, PW_RegistrationRequestDto request) {
        amountDue = 0;
        tickets = new Map<Id, PW_Ticket_Type__c>(event.PW_Ticket_Types__r);
        sessions = new Map<Id, PW_Event_Session__c>(event.PW_Sessions__r);
        party = request.attendees.size();
        for (PW_AttendeeInputDto attendee : request.attendees) {
            PW_Ticket_Type__c ticket = checkedTicket(attendee);
            amountDue += ticket.PW_Price__c == null ? 0 : ticket.PW_Price__c;
            addOne(ticketsWanted, ticket.Id);
            for (Id sessionId : attendee.sessionIds == null ? new List<Id>() : attendee.sessionIds) {
                if (!sessions.containsKey(sessionId)) {
                    throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'A session is not part of the event');
                }
                addOne(sessionsWanted, sessionId);
            }
        }
    }

    private PW_Ticket_Type__c checkedTicket(PW_AttendeeInputDto attendee) {
        PW_Ticket_Type__c ticket = tickets.get(attendee.ticketTypeId);
        if (ticket == null) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'The ticket is not part of the event');
        }
        if (
            !ticket.PW_Active__c ||
            !PW_EventRegistrationOnlineRules.isWithin(ticket.PW_Sales_Start__c, ticket.PW_Sales_End__c)
        ) {
            throw PW_Exception.validation(PW_EventRegistrationOnlineRules.LABEL_CLOSED, 'The ticket is not on sale');
        }
        if (attendee.minor == true && isAdultsOnly(ticket)) {
            throw PW_Exception.validation(LABEL_TOO_YOUNG, 'A minor picked an adults-only ticket');
        }
        return ticket;
    }

    /**
     * Refuses the booking when a picked session has no room for everyone who picked it.
     * @param usage what the event already uses
     */
    public void requireSessionRoom(PW_EventRegistrationOnlineUsage usage) {
        for (Id sessionId : sessionsWanted.keySet()) {
            if (
                !PW_EventRegistrationOnlineUsage.fits(
                    usage.sessionSpotsLeft(sessions.get(sessionId)),
                    sessionsWanted.get(sessionId)
                )
            ) {
                throw PW_Exception.validation(LABEL_SESSION_FULL, 'A session is full');
            }
        }
    }

    /**
     * Whether the whole party fits in the event and in each ticket type.
     * @param usage what the event already uses
     * @param event the event
     * @return true when there is a spot for everyone
     */
    public Boolean fits(PW_EventRegistrationOnlineUsage usage, PW_Event__c event) {
        Boolean fits = PW_EventRegistrationOnlineUsage.fits(usage.eventSpotsLeft(event), party);
        for (Id ticketId : ticketsWanted.keySet()) {
            fits =
                fits &&
                PW_EventRegistrationOnlineUsage.fits(
                    usage.ticketSpotsLeft(tickets.get(ticketId)),
                    ticketsWanted.get(ticketId)
                );
        }
        return fits;
    }

    private static Boolean isAdultsOnly(PW_Ticket_Type__c ticket) {
        return ticket.PW_Minimum_Age__c != null && ticket.PW_Minimum_Age__c >= ADULT_AGE;
    }

    private void addOne(Map<Id, Integer> counts, Id key) {
        counts.put(key, (counts.containsKey(key) ? counts.get(key) : 0) + 1);
    }
}
