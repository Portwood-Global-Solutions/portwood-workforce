// Regression script for EVT-006 (UI, through the screens): Register for an event.
// Skeleton written by tools/generators/regression from the @card:EVT-006 scenarios in
// score/acceptance/evt.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('EVT-006 Register for an event', () => {
    test.fixme('A guest registers for a free event @card:EVT-006', { tag: '@ui' }, async () => {
        // Tags: @card:EVT-006 @api @ui @op:EventRegistration.listPublicEvents @op:EventRegistration.getPublicEvent @op:EventRegistration.registerPublic @public
        // Given a Published Event "Spring Fun Run" 21 days from today with Ticket Type "Adult" at price 0
        // And a guest with no session on the portal
        // When the guest clicks Events, opens "Spring Fun Run", clicks Register, and fills in "Noa Park" and "noa.park@example.org"
        // Then the page says to check email for the ticket
        // And a Registration for Noa exists on the Event with Status "Registered"
        // And a PW_Event_Ticket email is queued to "noa.park@example.org"
        // And no request on the page carries a session field
    });

    test.fixme('A signed-in volunteer registers in one click @card:EVT-006', { tag: '@ui' }, async () => {
        // Tags: @card:EVT-006 @api @ui @op:EventRegistration.registerMe @op:EventRegistration.listMyTickets @guest
        // Given a Published Event "Spring Fun Run" 21 days from today with Ticket Type "Adult" at price 0
        // And a volunteer "Ana Ruiz" is signed in to the portal
        // When Ana opens "Spring Fun Run" and clicks Register
        // Then she is not asked for her name or email
        // And her ticket shows under My tickets with its QR code
        // And the session goes only in the POST body, never in a URL or a log line
    });

    test.fixme('A full event offers the waitlist @card:EVT-006', { tag: '@ui' }, async () => {
        // Tags: @card:EVT-006 @api @ui @op:EventRegistration.getPublicEvent @op:EventRegistration.registerMe @guest
        // Given a Published Event "Spring Fun Run" with Capacity 2, Waitlist checked, and 2 Registered seats
        // And a volunteer "Ana Ruiz" is signed in to the portal
        // When Ana opens "Spring Fun Run" and clicks Join the waitlist
        // Then the page shows she is number 1 on the waitlist
        // And Ana's Registration has Status "Waitlisted" and Waitlist Position 1
    });

    test.fixme(
        'The events page sends a person with an expired session to Sign in @card:EVT-006',
        { tag: '@ui' },
        async () => {
            // Tags: @card:EVT-006 @ui @op:EventRegistration.registerMe @guest @security
            // Given a Published Event "Spring Fun Run"
            // And the browser holds an expired session for Ana
            // When Ana clicks Register on "Spring Fun Run" and the answer is 401
            // Then the stored session is cleared
            // And the page shows Sign in
            // And no other signed-in operation is called
        }
    );

    test.fixme(
        'The register form explains closed sign-ups, age limits, and too many tries @card:EVT-006',
        { tag: '@ui' },
        async () => {
            // Tags: @card:EVT-006 @ui @op:EventRegistration.registerPublic @public @negative
            // Given a guest with no session on the Register form of "Spring Fun Run"
            // When registerPublic answers with "PW_Error_Evt_Registration_Closed", then "PW_Error_Evt_Too_Young", then "PW_Error_Rate_Limited"
            // Then the form shows each message in plain words on the step
        }
    );

    test.fixme(
        'An unpublished event link says the event is not published yet @card:EVT-006',
        { tag: '@ui' },
        async () => {
            // Tags: @card:EVT-006 @ui @op:EventRegistration.getPublicEvent @public @negative
            // Given a Draft Event "Fall Gala"
            // And a guest with no session
            // When the guest opens the portal link for "Fall Gala"
            // Then the page shows the message for "PW_Error_Evt_Not_Published" in plain words
        }
    );

    test.fixme(
        'The events page works by keyboard, on a small screen, and zoomed in @card:EVT-006',
        { tag: '@ui' },
        async () => {
            // Tags: @card:EVT-006 @ui @op:EventRegistration.listPublicEvents @public @a11y
            // Given 200 Published Events in the fixtures
            // And a guest with no session
            // When the guest pages and sorts the events list with only the keyboard at 320 px wide and at 200% zoom
            // Then every control is reachable with visible focus and nothing is cut off
            // And axe finds no WCAG 2.1 AA violations
        }
    );

    test.fixme('The event shows on the portal after publishing @card:EVT-006', { tag: '@ui' }, async () => {
        // Tags: @card:EVT-006 @api @ui @op:EventRegistration.publishEvent @op:EventRegistration.listPublicEvents @public
        // Given a coordinator has just published the Event "Book Swap" 14 days from today with Show on Portal checked and Who Can See It "Public"
        // When a guest with no session opens the portal Events page, which calls EventRegistration.listPublicEvents (built by EVT-003, shown by EVT-006)
        // Then "Book Swap" is listed with its date, place, and spots left
        // And opening it shows the "General" ticket type
    });
});
