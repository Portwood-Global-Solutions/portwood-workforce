/**
 * Turns events and registrations into the allow-listed answers the portal gets. No other field of
 * a record ever leaves the Online part of the EventRegistration service.
 */
public inherited sharing class PW_EventRegistrationOnlineViews {
    /**
     * Public pages for the events, with spots left on each event, ticket type, and session.
     * @param events the events with their Ticket Types, Sessions, and Location name
     * @param usage what each event already uses
     * @param portalBase the portal's address, ending in a slash, or blank
     * @return one page per event
     */
    public static List<PW_PublicEventViewDto> publicEvents(
        List<PW_Event__c> events,
        PW_EventRegistrationOnlineUsage usage,
        String portalBase
    ) {
        List<PW_PublicEventViewDto> views = new List<PW_PublicEventViewDto>();
        for (PW_Event__c event : events) {
            PW_PublicEventViewDto view = new PW_PublicEventViewDto();
            view.eventId = event.Id;
            view.name = event.Name;
            view.descriptionHtml = event.PW_Description__c;
            view.startsAt = event.PW_Start__c;
            view.endsAt = event.PW_End__c;
            view.locationName = event.PW_Location__r?.Name;
            view.virtualEvent = String.isNotBlank(event.PW_Virtual_Link__c);
            view.spotsLeft = usage.eventSpotsLeft(event);
            view.shareUrl = portalBase + '#/events/' + event.Id;
            view.ticketTypes = new List<PW_PublicTicketTypeDto>();
            for (PW_Ticket_Type__c ticket : event.PW_Ticket_Types__r) {
                if (ticket.PW_Active__c) {
                    view.ticketTypes.add(publicTicket(ticket, usage));
                }
            }
            view.sessions = new List<PW_PublicSessionDto>();
            for (PW_Event_Session__c session : event.PW_Sessions__r) {
                view.sessions.add(publicSession(session, usage));
            }
            views.add(view);
        }
        return views;
    }

    /**
     * The answer to a booking or a cancel.
     * @param registration the registration
     * @param checkoutKey the checkout request's key, or null when nothing is owed
     * @return the result; a ticket code only for a held spot
     */
    public static PW_RegistrationResultDto result(PW_Registration__c registration, String checkoutKey) {
        PW_RegistrationResultDto result = new PW_RegistrationResultDto();
        result.registrationId = registration.Id;
        result.status = registration.PW_Status__c;
        result.ticketCode = registration.PW_Status__c == PW_EventRegistrationOnlineRules.REGISTERED
            ? registration.PW_Check_In_Ref__c
            : null;
        result.paymentRequired = checkoutKey != null;
        result.checkoutRequestId = checkoutKey;
        return result;
    }

    /**
     * My Tickets entries.
     * @param registrations the person's registrations with their event, place, and attendees
     * @return one ticket per registration
     */
    public static List<PW_TicketViewDto> tickets(List<PW_Registration__c> registrations) {
        List<PW_TicketViewDto> tickets = new List<PW_TicketViewDto>();
        for (PW_Registration__c registration : registrations) {
            PW_TicketViewDto ticket = new PW_TicketViewDto();
            ticket.registrationId = registration.Id;
            ticket.eventName = registration.PW_Event__r.Name;
            ticket.startsAt = registration.PW_Event__r.PW_Start__c;
            ticket.locationName = registration.PW_Event__r.PW_Location__r?.Name;
            ticket.ticketCode = registration.PW_Check_In_Ref__c;
            ticket.partySize = PW_EventRegistrationOnlineUsage.partyOf(registration);
            ticket.status = registration.PW_Status__c;
            ticket.attendeeNames = new List<String>();
            for (PW_Attendee__c attendee : registration.PW_Attendees__r) {
                ticket.attendeeNames.add(
                    attendee.PW_Contact__c == null ? attendee.PW_Guest_Name__c : attendee.PW_Contact__r.Name
                );
            }
            tickets.add(ticket);
        }
        return tickets;
    }

    private static PW_PublicTicketTypeDto publicTicket(
        PW_Ticket_Type__c ticket,
        PW_EventRegistrationOnlineUsage usage
    ) {
        PW_PublicTicketTypeDto shown = new PW_PublicTicketTypeDto();
        shown.ticketTypeId = ticket.Id;
        shown.name = ticket.Name;
        shown.price = ticket.PW_Price__c == null ? 0 : ticket.PW_Price__c;
        shown.spotsLeft = usage.ticketSpotsLeft(ticket);
        shown.requiresWaiver = ticket.PW_Requires_Waiver__c;
        shown.minimumAge = ticket.PW_Minimum_Age__c?.intValue();
        return shown;
    }

    private static PW_PublicSessionDto publicSession(
        PW_Event_Session__c session,
        PW_EventRegistrationOnlineUsage usage
    ) {
        PW_PublicSessionDto shown = new PW_PublicSessionDto();
        shown.sessionId = session.Id;
        shown.name = session.Name;
        shown.startsAt = session.PW_Start__c;
        shown.endsAt = session.PW_End__c;
        shown.room = session.PW_Room__c;
        shown.spotsLeft = usage.sessionSpotsLeft(session);
        return shown;
    }
}
