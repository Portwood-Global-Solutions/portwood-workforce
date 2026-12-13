// Regression script for EVT-002 (API, through the Apex REST resources): Event registration service: door.
// Skeleton written by tools/generators/regression from the @card:EVT-002 scenarios in
// score/acceptance/evt.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('EVT-002 Event registration service: door', () => {
    test.fixme(
        'Staff scan a QR ticket at the door (Event Check-in, Salesforce mobile app) @card:EVT-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:EVT-002 @api @op:EventRegistration.scanTicket
            // Given a Published Event "Spring Fun Run" happening today
            // And a Registration for "Ana Ruiz" with Status "Registered", Party Size 2, and QR Code "K7Q2M9XA"
            // And the Registration has 2 Attendees, "Ana Ruiz" and "Leo Ruiz", not checked in
            //   """
            //   Registration = PW_Registration__c (PW_Check_In_Ref__c = K7Q2M9XA, PW_Party_Size__c = 2)
            //   Attendee = PW_Attendee__c (PW_Checked_In_At__c blank)
            //   """
            // And a user with the EventStaff permission set group
            // When the event staff member scans ticket code "K7Q2M9XA" for the event
            // Then the answer has outcome "Admitted", messageKey "events.scan.admitted", partyName "Ana Ruiz", partySize 2, and the Registration's Id
            // And the Registration has Status "Attended"
            // And both Attendees have Checked In At set to now
            // And the call stays within 3 SOQL queries and 2 DML statements
        }
    );

    test.fixme(
        'A ticket for another event or a cancelled ticket is not admitted @card:EVT-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:EVT-002 @api @op:EventRegistration.scanTicket
            // Given Published Events "Spring Fun Run" and "Book Swap" happening today
            // And a Registration on "Book Swap" with QR Code "BOOK0001" and Status "Registered"
            // And a Registration on "Spring Fun Run" with QR Code "RUN00002" and Status "Cancelled"
            // And a user with the EventStaff permission set group
            // When the event staff member scans "BOOK0001", "RUN00002", and "NOPE9999" for "Spring Fun Run"
            // Then the outcomes are "WrongEvent", "Cancelled", and "NotFound" in that order
            // And their messageKeys are "events.scan.wrongEvent", "events.scan.cancelled", and "events.scan.notFound"
            // And no Registration or Attendee changes
        }
    );

    test.fixme('Scan ticket is refused when the code is blank or too long @card:EVT-002', { tag: '@api' }, async () => {
        // Tags: @card:EVT-002 @api @op:EventRegistration.scanTicket @negative
        // Given a Published Event "Spring Fun Run" happening today
        // And a user with the EventStaff permission set group
        // When the event staff member scans a ticket code that is blank and then one 65 characters long
        // Then both calls are refused with "PW_Error_Validation"
    });

    test.fixme(
        'Scan ticket runs in user mode for a user with no Portwood permission set @card:EVT-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:EVT-002 @api @op:EventRegistration.scanTicket @negative @security
            // Given a Published Event "Spring Fun Run" happening today with a Registration whose QR Code is "K7Q2M9XA"
            // And a user with none of the Coordinator, EventStaff, or ChapterCoordinator permission set groups
            // When that user scans "K7Q2M9XA" for the event
            // Then the call is refused with "PW_Error_Not_Authorized" before the service runs
            // And the Registration still has Status "Registered" and no Attendee is checked in
        }
    );

    test.fixme('Scan a ticket on an event with 200 registrations @card:EVT-002', { tag: '@api' }, async () => {
        // Tags: @card:EVT-002 @api @op:EventRegistration.scanTicket @bulk
        // Given a Published Event "Spring Fun Run" happening today
        // And 200 Registrations on the Event, each with its own QR Code and one Attendee
        // And a user with the EventStaff permission set group
        // When the event staff member scans the QR Code of the 137th Registration
        // Then the answer has outcome "Admitted" for that Registration
        // And only that Registration changes to Status "Attended"
        // And the call stays within 3 SOQL queries, 2 DML statements, and 500 ms of CPU
    });

    test.fixme('Staff register someone at the door @card:EVT-002', { tag: '@api' }, async () => {
        // Tags: @card:EVT-002 @api @op:EventRegistration.registerWalkUp
        // Given a Published Event "Spring Fun Run" happening today with Ticket Type "Adult" at price 0 and 10 spots left
        // And no Contact with email "maya.lopez@example.org"
        // And a user with the EventStaff permission set group
        // When the event staff member registers a walk-up for Maya Lopez, email "maya.lopez@example.org", one "Adult" attendee
        // Then a Contact "Maya Lopez" with email "maya.lopez@example.org" exists
        // And a Registration on the Event for Maya has Source "Walk-Up", Status "Registered", and Party Size 1
        // And it has one Attendee for Maya with Ticket Type "Adult"
        // And the answer has status "Registered", a ticketCode, and paymentRequired false
        // And the call stays within 6 SOQL queries and 3 DML statements
    });

    test.fixme('A walk-up with a known email uses the existing contact @card:EVT-002', { tag: '@api' }, async () => {
        // Tags: @card:EVT-002 @api @op:EventRegistration.registerWalkUp
        // Given a Published Event "Spring Fun Run" happening today with Ticket Type "Adult" at price 0
        // And a Contact "Ana Ruiz" with email "ana.ruiz@example.org"
        // And a user with the EventStaff permission set group
        // When the event staff member registers a walk-up for Ana Ruiz, email "ana.ruiz@example.org", one "Adult" attendee
        // Then no new Contact is created
        // And the new Registration's Registrant is the existing Contact "Ana Ruiz"
    });

    test.fixme(
        'Register walk up is refused: This ticket is sold out. You can join the waitlist @card:EVT-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:EVT-002 @api @op:EventRegistration.registerWalkUp @negative
            // Given a Published Event "Spring Fun Run" happening today with Ticket Type "Adult" with Capacity 2
            // And 2 Registrations with Status "Registered" on Ticket Type "Adult"
            // And a user with the EventStaff permission set group
            // When the event staff member registers a walk-up for Maya Lopez with one "Adult" attendee
            // Then the call is refused with "PW_Error_Evt_Sold_Out"
            // And no Contact, Registration, or Attendee is created
        }
    );

    test.fixme('Register walk up is refused when no name is given @card:EVT-002', { tag: '@api' }, async () => {
        // Tags: @card:EVT-002 @api @op:EventRegistration.registerWalkUp @negative
        // Given a Published Event "Spring Fun Run" happening today with Ticket Type "Adult" at price 0
        // And a user with the EventStaff permission set group
        // When the event staff member registers a walk-up with no attendees and no last name
        // Then the call is refused with "PW_Error_Validation"
        // And no Registration is created
    });
});
