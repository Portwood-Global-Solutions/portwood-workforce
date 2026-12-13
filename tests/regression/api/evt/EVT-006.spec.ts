// Regression script for EVT-006 (API, through the Apex REST resources): Register for an event.
// Skeleton written by tools/generators/regression from the @card:EVT-006 scenarios in
// score/acceptance/evt.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('EVT-006 Register for an event', () => {
    test.fixme('A guest registers for a free event @card:EVT-006', { tag: '@api' }, async () => {
        // Tags: @card:EVT-006 @api @ui @op:EventRegistration.listPublicEvents @op:EventRegistration.getPublicEvent @op:EventRegistration.registerPublic @public
        // Given a Published Event "Spring Fun Run" 21 days from today with Ticket Type "Adult" at price 0
        // And a guest with no session on the portal
        // When the guest clicks Events, opens "Spring Fun Run", clicks Register, and fills in "Noa Park" and "noa.park@example.org"
        // Then the page says to check email for the ticket
        // And a Registration for Noa exists on the Event with Status "Registered"
        // And a PW_Event_Ticket email is queued to "noa.park@example.org"
        // And no request on the page carries a session field
    });

    test.fixme('A signed-in volunteer registers in one click @card:EVT-006', { tag: '@api' }, async () => {
        // Tags: @card:EVT-006 @api @ui @op:EventRegistration.registerMe @op:EventRegistration.listMyTickets @guest
        // Given a Published Event "Spring Fun Run" 21 days from today with Ticket Type "Adult" at price 0
        // And a volunteer "Ana Ruiz" is signed in to the portal
        // When Ana opens "Spring Fun Run" and clicks Register
        // Then she is not asked for her name or email
        // And her ticket shows under My tickets with its QR code
        // And the session goes only in the POST body, never in a URL or a log line
    });

    test.fixme('A full event offers the waitlist @card:EVT-006', { tag: '@api' }, async () => {
        // Tags: @card:EVT-006 @api @ui @op:EventRegistration.getPublicEvent @op:EventRegistration.registerMe @guest
        // Given a Published Event "Spring Fun Run" with Capacity 2, Waitlist checked, and 2 Registered seats
        // And a volunteer "Ana Ruiz" is signed in to the portal
        // When Ana opens "Spring Fun Run" and clicks Join the waitlist
        // Then the page shows she is number 1 on the waitlist
        // And Ana's Registration has Status "Waitlisted" and Waitlist Position 1
    });

    test.fixme('The event shows on the portal after publishing @card:EVT-006', { tag: '@api' }, async () => {
        // Tags: @card:EVT-006 @api @ui @op:EventRegistration.publishEvent @op:EventRegistration.listPublicEvents @public
        // Given a coordinator has just published the Event "Book Swap" 14 days from today with Show on Portal checked and Who Can See It "Public"
        // When a guest with no session opens the portal Events page, which calls EventRegistration.listPublicEvents (built by EVT-003, shown by EVT-006)
        // Then "Book Swap" is listed with its date, place, and spots left
        // And opening it shows the "General" ticket type
    });
});
