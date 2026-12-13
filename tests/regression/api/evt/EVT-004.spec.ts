// Regression script for EVT-004 (API, through the Apex REST resources): Create an event.
// Skeleton written by tools/generators/regression from the @card:EVT-004 scenarios in
// score/acceptance/evt.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('EVT-004 Create an event', () => {
    test.fixme('A coordinator publishes a free event with one session @card:EVT-004', { tag: '@api' }, async () => {
        // Tags: @card:EVT-004 @api @ui @op:EventRegistration.saveEventDraft @op:EventRegistration.publishEvent
        // Given a Program "Community Meals" and a Location "Riverside Hall"
        // And a coordinator on the Events screen
        // When the coordinator clicks New Event, types the name "Book Swap", the date 14 days from today from 10:00 to 12:00, and the place "Riverside Hall", adds one session "Swap Hour", adds one free ticket type "General" with 60 spots, and clicks Publish on the Review step
        // Then an Event "Book Swap" exists with Status "Published", one Event Session "Swap Hour", and one Ticket Type "General" at price 0 with Capacity 60
        // And the screen shows the event as Published with its public link
        // And the Events list shows "Book Swap" with 0 registered
    });

    test.fixme('A paid ticket needs the payment slot set up @card:EVT-004', { tag: '@api' }, async () => {
        // Tags: @card:EVT-004 @api @ui @op:EventRegistration.saveEventDraft @op:EventRegistration.publishEvent @negative
        // Given a Program "Community Meals"
        // And the payments provider slot is not ready
        // And a coordinator in the New Event wizard on the Tickets step
        // When the coordinator adds a ticket type "Supporter" at price 25.00 and goes on to Publish
        // Then the event is not published
        // And the step shows the message for "PW_Error_Prv_Slot_Not_Ready" with a link to the Plug in a provider steps
        // And a free ticket type can still be published once the paid one is removed
    });

    test.fixme('The event shows on the portal after publishing @card:EVT-004', { tag: '@api' }, async () => {
        // Tags: @card:EVT-004 @api @ui @op:EventRegistration.publishEvent @public
        // Given a coordinator has just published the Event "Book Swap" 14 days from today with Show on Portal checked and Who Can See It "Public"
        // When a guest with no session opens the portal Events page, which calls EventRegistration.listPublicEvents (built by EVT-003, shown by EVT-006)
        // Then "Book Swap" is listed with its date, place, and spots left
        // And opening it shows the "General" ticket type
    });
});
