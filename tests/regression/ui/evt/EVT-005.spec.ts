// Regression script for EVT-005 (UI, through the screens): Check people in at an event.
// Skeleton written by tools/generators/regression from the @card:EVT-005 scenarios in
// score/acceptance/evt.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('EVT-005 Check people in at an event', () => {
    test.fixme('A scanned ticket checks the person in @card:EVT-005', { tag: '@ui' }, async () => {
        // Tags: @card:EVT-005 @api @ui @op:EventRegistration.scanTicket
        // Given a Published Event "Spring Fun Run" happening today
        // And a Registration for "Ana Ruiz" with Party Size 2 and QR Code "K7Q2M9XA"
        // And a user with the EventStaff permission set group on the Door screen for the event
        // When the event staff member scans the ticket "K7Q2M9XA"
        // Then the scan box shows a green check with "Ana Ruiz" and a party of 2
        // And the checked-in count goes up by 2
        // And the Registration has Status "Attended"
    });

    test.fixme('A ticket scanned twice says it was already used @card:EVT-005', { tag: '@ui' }, async () => {
        // Tags: @card:EVT-005 @api @ui @op:EventRegistration.scanTicket
        // Given a Published Event "Spring Fun Run" happening today
        // And a Registration for "Ana Ruiz" with QR Code "K7Q2M9XA" that was scanned 10 minutes ago
        // And a user with the EventStaff permission set group on the Door screen for the event
        // When the event staff member scans the ticket "K7Q2M9XA" again
        // Then the answer has outcome "AlreadyAdmitted"
        // And the screen says the ticket was already used, in words and with an icon, not color alone
        // And the checked-in count does not change
        // And the Attendees' Checked In At times do not change
    });

    test.fixme('A walk-up is registered at the door @card:EVT-005', { tag: '@ui' }, async () => {
        // Tags: @card:EVT-005 @api @ui @op:EventRegistration.registerWalkUp
        // Given a Published Event "Spring Fun Run" happening today with Ticket Type "Adult" at price 0 and spots left
        // And a user with the EventStaff permission set group on the Door screen for the event
        // When the event staff member clicks Add walk-up and enters "Maya Lopez", "maya.lopez@example.org", one "Adult" ticket
        // Then a Registration for Maya with Source "Walk-Up" exists on the Event
        // And the screen shows Maya as registered
        // And the registered count goes up by 1
    });

    test.fixme('The door screen explains a sold-out ticket @card:EVT-005', { tag: '@ui' }, async () => {
        // Tags: @card:EVT-005 @ui @op:EventRegistration.registerWalkUp @negative
        // Given a Published Event "Spring Fun Run" happening today whose only Ticket Type "Adult" is sold out
        // And a user with the EventStaff permission set group on the Door screen for the event
        // When the event staff member tries to add a walk-up with an "Adult" ticket
        // Then the Add walk-up box shows the message for "PW_Error_Evt_Sold_Out" in plain words
    });

    test.fixme('The door screen explains a blank ticket code @card:EVT-005', { tag: '@ui' }, async () => {
        // Tags: @card:EVT-005 @ui @op:EventRegistration.scanTicket @negative
        // Given a user with the EventStaff permission set group on the Door screen for an event happening today
        // When the event staff member submits the scan box empty
        // Then the scan box shows the message for "PW_Error_Validation" in plain words
    });

    test.fixme('The door screen works by keyboard alone @card:EVT-005', { tag: '@ui' }, async () => {
        // Tags: @card:EVT-005 @ui @op:EventRegistration.listEvents @a11y
        // Given 200 Events in the fixtures
        // And a user with the EventStaff permission set group on the Door screen
        // When the user picks an event, types a ticket code, and opens Add walk-up using only the keyboard
        // Then every control is reachable with visible focus
        // And axe finds no WCAG 2.1 AA violations
    });
});
