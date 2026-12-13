/**
 * The staff view of an event's ticket types, for EventView.ticketTypes: active ticket types only,
 * each with its price and the seats it has left. Seats taken are Registered and Attended
 * bookings (party size included), counted for every event in one aggregate query.
 */
public inherited sharing class PW_EventTicketTypeViews {
    private final Map<Id, List<PW_Ticket_Type__c>> ticketsByEvent = new Map<Id, List<PW_Ticket_Type__c>>();
    private final Map<Id, Integer> seatsTaken;

    /**
     * Ticket types from events read by PW_EventRegistrationSetupSelector, with their ticket types.
     * @param events the events
     */
    public PW_EventTicketTypeViews(List<PW_Event__c> events) {
        for (PW_Event__c event : events) {
            keep(event.Id, event.PW_Ticket_Types__r);
        }
        seatsTaken = countSeats();
    }

    /**
     * Ticket types of one event that were just saved.
     * @param eventId the event
     * @param tickets its ticket types
     */
    public PW_EventTicketTypeViews(Id eventId, List<PW_Ticket_Type__c> tickets) {
        keep(eventId, tickets);
        seatsTaken = countSeats();
    }

    /**
     * One event's active ticket types, with the seats each has left.
     * @param eventId the event
     * @return its ticket types; remaining is blank when a ticket type has no capacity
     */
    public List<PW_EventTicketTypeViewDto> forEvent(Id eventId) {
        List<PW_EventTicketTypeViewDto> views = new List<PW_EventTicketTypeViewDto>();
        List<PW_Ticket_Type__c> tickets = ticketsByEvent.get(eventId);
        for (PW_Ticket_Type__c ticket : tickets == null ? new List<PW_Ticket_Type__c>() : tickets) {
            PW_EventTicketTypeViewDto view = new PW_EventTicketTypeViewDto();
            view.ticketTypeId = ticket.Id;
            view.name = ticket.Name;
            view.price = ticket.PW_Price__c;
            view.remaining = remaining(ticket);
            views.add(view);
        }
        return views;
    }

    private void keep(Id eventId, List<PW_Ticket_Type__c> tickets) {
        List<PW_Ticket_Type__c> active = new List<PW_Ticket_Type__c>();
        for (PW_Ticket_Type__c ticket : tickets) {
            if (ticket.PW_Active__c == true) {
                active.add(ticket);
            }
        }
        ticketsByEvent.put(eventId, active);
    }

    private Map<Id, Integer> countSeats() {
        Set<Id> ticketIds = new Set<Id>();
        for (List<PW_Ticket_Type__c> tickets : ticketsByEvent.values()) {
            ticketIds.addAll(new Map<Id, PW_Ticket_Type__c>(tickets).keySet());
        }
        return ticketIds.isEmpty()
            ? new Map<Id, Integer>()
            : new PW_EventRegistrationSetupSelector().selectSeatsTaken(ticketIds);
    }

    private Integer remaining(PW_Ticket_Type__c ticket) {
        if (ticket.PW_Capacity__c == null) {
            return null;
        }
        Integer taken = seatsTaken.get(ticket.Id);
        return Math.max(0, ticket.PW_Capacity__c.intValue() - (taken == null ? 0 : taken));
    }
}
