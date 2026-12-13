/**
 * How many spots each event, ticket type, and session already uses, counted from the
 * registrations that hold a spot, and the last waitlist place on each event.
 */
public inherited sharing class PW_EventRegistrationOnlineUsage {
    private static final Pattern ID_FORMAT = Pattern.compile('[a-zA-Z0-9]{15}|[a-zA-Z0-9]{18}');
    private final Map<Id, Integer> byEvent = new Map<Id, Integer>();
    private final Map<Id, Integer> byTicket = new Map<Id, Integer>();
    private final Map<Id, Integer> bySession = new Map<Id, Integer>();
    private final Map<Id, Integer> placeByEvent = new Map<Id, Integer>();

    /**
     * Counts the registrations.
     * @param live registrations that hold a spot or wait in line, with their Attendees
     */
    public PW_EventRegistrationOnlineUsage(List<PW_Registration__c> live) {
        for (PW_Registration__c registration : live) {
            if (registration.PW_Status__c == PW_EventRegistrationOnlineRules.WAITLISTED) {
                Integer place = toInt(registration.PW_Waitlist_Position__c, 0);
                placeByEvent.put(
                    registration.PW_Event__c,
                    Math.max(place, count(placeByEvent, registration.PW_Event__c))
                );
            } else {
                Integer party = partyOf(registration);
                add(byEvent, registration.PW_Event__c, party);
                countPeople(registration, party);
            }
        }
    }

    /**
     * The people in a booking: its Party Size, or 1 when blank.
     * @param registration the booking
     * @return how many spots it holds
     */
    public static Integer partyOf(PW_Registration__c registration) {
        return toInt(registration.PW_Party_Size__c, 1);
    }

    /**
     * Spots left on the event after registrations and held spots.
     * @param event the event with Capacity and Reserved Spots
     * @return spots left, never below 0; null when the event has no limit
     */
    public Integer eventSpotsLeft(PW_Event__c event) {
        if (event.PW_Capacity__c == null) {
            return null;
        }
        Integer left =
            event.PW_Capacity__c.intValue() -
            count(byEvent, event.Id) -
            toInt(event.PW_Reserved_Spots__c, 0);
        return Math.max(0, left);
    }

    /**
     * Spots left on a ticket type.
     * @param ticket the ticket type
     * @return spots left; null when it has no limit
     */
    public Integer ticketSpotsLeft(PW_Ticket_Type__c ticket) {
        return spotsLeft(ticket.PW_Capacity__c, byTicket, ticket.Id);
    }

    /**
     * Spots left in a session.
     * @param session the session
     * @return spots left; null when it has no limit
     */
    public Integer sessionSpotsLeft(PW_Event_Session__c session) {
        return spotsLeft(session.PW_Capacity__c, bySession, session.Id);
    }

    /**
     * The last waitlist place on the event.
     * @param eventId the event
     * @return the highest Waitlist Position, or 0 when nobody waits
     */
    public Integer lastPlace(Id eventId) {
        return count(placeByEvent, eventId);
    }

    /**
     * Whether a number of people fits in what is left.
     * @param left spots left, or null for no limit
     * @param wanted people asking
     * @return true when they fit
     */
    public static Boolean fits(Integer left, Integer wanted) {
        return left == null || wanted <= left;
    }

    private void countPeople(PW_Registration__c registration, Integer party) {
        if (registration.PW_Attendees__r.isEmpty()) {
            add(byTicket, registration.PW_Ticket_Type__c, party);
            return;
        }
        for (PW_Attendee__c attendee : registration.PW_Attendees__r) {
            add(
                byTicket,
                attendee.PW_Ticket_Type__c == null ? registration.PW_Ticket_Type__c : attendee.PW_Ticket_Type__c,
                1
            );
            for (
                String sessionId : String.isBlank(attendee.PW_Session_Choices__c)
                    ? new List<String>()
                    : attendee.PW_Session_Choices__c.split(',')
            ) {
                add(bySession, asId(sessionId), 1);
            }
        }
    }

    private static Id asId(String value) {
        String trimmed = value.trim();
        return ID_FORMAT.matcher(trimmed).matches() ? Id.valueOf(trimmed) : null;
    }

    private static void add(Map<Id, Integer> counts, Id key, Integer amount) {
        if (key != null) {
            counts.put(key, count(counts, key) + amount);
        }
    }

    private static Integer count(Map<Id, Integer> counts, Id key) {
        return counts.containsKey(key) ? counts.get(key) : 0;
    }

    private static Integer spotsLeft(Decimal capacity, Map<Id, Integer> counts, Id key) {
        return capacity == null ? null : Math.max(0, capacity.intValue() - count(counts, key));
    }

    private static Integer toInt(Decimal value, Integer fallback) {
        return value == null ? fallback : value.intValue();
    }
}
