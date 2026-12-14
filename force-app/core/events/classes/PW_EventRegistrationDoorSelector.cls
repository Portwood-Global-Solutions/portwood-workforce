/**
 * Reads for the event door: tickets scanned at check-in and what a walk-up registration needs.
 * Every query runs in user mode with bind variables, so event staff see only the events,
 * registrations, and people their permission sets and sharing allow.
 */
public inherited sharing class PW_EventRegistrationDoorSelector {
    /** Registration statuses that hold a spot. */
    public static final Set<String> HOLDING_STATUSES = new Set<String>{ 'Registered', 'Attended' };

    /**
     * Reads the registration whose QR code was scanned, with its people.
     * @param ticketCode the QR code, as stored
     * @return the registration with its Attendees, or null when no visible registration has it
     */
    public PW_Registration__c selectByTicketCode(String ticketCode) {
        List<PW_Registration__c> found = [
            SELECT
                Id,
                PW_Event__c,
                PW_Status__c,
                PW_Party_Size__c,
                PW_Registrant__r.Name,
                (SELECT Id FROM PW_Attendees__r WHERE PW_Checked_In_At__c = NULL LIMIT 20)
            FROM PW_Registration__c
            WHERE PW_Check_In_Ref__c = :ticketCode
            WITH USER_MODE
            LIMIT 1
        ];
        return found.isEmpty() ? null : found[0];
    }

    /**
     * Reads an event with the ticket types a walk-up asks for.
     * @param eventId the event
     * @param ticketTypeIds the ticket types asked for
     * @return the event with those of its active ticket types, or null when it is not visible
     */
    public PW_Event__c selectEventWithTickets(Id eventId, Set<Id> ticketTypeIds) {
        List<PW_Event__c> found = [
            SELECT
                Id,
                PW_Status__c,
                PW_Capacity__c,
                PW_Registered_Count__c,
                PW_Waitlist_Enabled__c,
                (
                    SELECT Id, PW_Price__c, PW_Capacity__c
                    FROM PW_Ticket_Types__r
                    WHERE Id IN :ticketTypeIds AND PW_Active__c = TRUE
                    LIMIT 20
                )
            FROM PW_Event__c
            WHERE Id = :eventId
            WITH USER_MODE
            LIMIT 1
        ];
        return found.isEmpty() ? null : found[0];
    }

    /**
     * Counts the people holding each ticket type: Attendees of registrations that hold a spot, plus
     * the party size of such registrations that have no Attendees yet.
     * @param ticketTypeIds the ticket types
     * @return people per ticket type
     */
    public Map<Id, Integer> countHeld(Set<Id> ticketTypeIds) {
        Map<Id, Integer> held = new Map<Id, Integer>();
        for (AggregateResult row : [
            SELECT PW_Ticket_Type__c ticketType, COUNT(Id) people
            FROM PW_Attendee__c
            WHERE PW_Ticket_Type__c IN :ticketTypeIds AND PW_Registration__r.PW_Status__c IN :HOLDING_STATUSES
            WITH USER_MODE
            GROUP BY PW_Ticket_Type__c
        ]) {
            add(held, (Id) row.get('ticketType'), (Decimal) row.get('people'));
        }
        for (AggregateResult row : [
            SELECT PW_Ticket_Type__c ticketType, SUM(PW_Party_Size__c) people
            FROM PW_Registration__c
            WHERE
                PW_Ticket_Type__c IN :ticketTypeIds
                AND PW_Status__c IN :HOLDING_STATUSES
                AND Id NOT IN (SELECT PW_Registration__c FROM PW_Attendee__c)
            WITH USER_MODE
            GROUP BY PW_Ticket_Type__c
        ]) {
            add(held, (Id) row.get('ticketType'), (Decimal) row.get('people'));
        }
        return held;
    }

    /**
     * Finds a person by email address.
     * @param email the address
     * @return the oldest visible Contact with it, or null
     */
    public Contact selectContactByEmail(String email) {
        List<Contact> found = [
            SELECT Id, Name
            FROM Contact
            WHERE Email = :email
            WITH USER_MODE
            ORDER BY CreatedDate ASC, Id ASC
            LIMIT 1
        ];
        return found.isEmpty() ? null : found[0];
    }

    private static void add(Map<Id, Integer> held, Id ticketTypeId, Decimal people) {
        held.put(ticketTypeId, (held.get(ticketTypeId) ?? 0) + (people ?? 0).intValue());
    }
}
