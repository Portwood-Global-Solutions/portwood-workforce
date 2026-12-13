// Regression script for EVT-004 (UI, through the screens): Create an event.
// Skeleton written by tools/generators/regression from the @card:EVT-004 scenarios in
// score/acceptance/evt.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('EVT-004 Create an event', () => {
    test.fixme('A coordinator publishes a free event with one session @card:EVT-004', { tag: '@ui' }, async () => {
        // Tags: @card:EVT-004 @api @ui @op:EventRegistration.saveEventDraft @op:EventRegistration.publishEvent
        // Given a Program "Community Meals" and a Location "Riverside Hall"
        // And a coordinator on the Events screen
        // When the coordinator clicks New Event, types the name "Book Swap", the date 14 days from today from 10:00 to 12:00, and the place "Riverside Hall", adds one session "Swap Hour", adds one free ticket type "General" with 60 spots, and clicks Publish on the Review step
        // Then an Event "Book Swap" exists with Status "Published", one Event Session "Swap Hour", and one Ticket Type "General" at price 0 with Capacity 60
        // And the screen shows the event as Published with its public link
        // And the Events list shows "Book Swap" with 0 registered
    });

    test.fixme('A paid ticket needs the payment slot set up @card:EVT-004', { tag: '@ui' }, async () => {
        // Tags: @card:EVT-004 @api @ui @op:EventRegistration.saveEventDraft @op:EventRegistration.publishEvent @negative
        // Given a Program "Community Meals"
        // And the payments provider slot is not ready
        // And a coordinator in the New Event wizard on the Tickets step
        // When the coordinator adds a ticket type "Supporter" at price 25.00 and goes on to Publish
        // Then the event is not published
        // And the step shows the message for "PW_Error_Prv_Slot_Not_Ready" with a link to the Plug in a provider steps
        // And a free ticket type can still be published once the paid one is removed
    });

    test.fixme('The event shows on the portal after publishing @card:EVT-004', { tag: '@ui' }, async () => {
        // Tags: @card:EVT-004 @api @ui @op:EventRegistration.publishEvent @public
        // Given a coordinator has just published the Event "Book Swap" 14 days from today with Show on Portal checked and Who Can See It "Public"
        // When a guest with no session opens the portal Events page, which calls EventRegistration.listPublicEvents (built by EVT-003, shown by EVT-006)
        // Then "Book Swap" is listed with its date, place, and spots left
        // And opening it shows the "General" ticket type
    });

    test.fixme(
        'The New event wizard reaches Publish with required answers only @card:EVT-004',
        { tag: '@ui' },
        async () => {
            // Tags: @card:EVT-004 @ui @op:EventRegistration.saveEventDraft @op:EventRegistration.publishEvent
            // Given a Program "Community Meals"
            // And a coordinator in the New Event wizard
            // When the coordinator fills only the required answers and presses only the blue button on every step
            // Then the wizard reaches the Review step and Publish
            // And saveEventDraft is called with the answers given
        }
    );

    test.fixme('Stop saves an event draft and the wizard resumes it @card:EVT-004', { tag: '@ui' }, async () => {
        // Tags: @card:EVT-004 @ui @op:EventRegistration.saveEventDraft
        // Given a coordinator in the New Event wizard who has typed the name "Book Swap" on the About step
        // When the coordinator presses the red Stop button
        // Then a Wizard Draft is saved
        // And reopening New Event resumes at the About step with "Book Swap" filled in
        // And Back is shown as a plain link
    });

    test.fixme('The wizard shows an end-before-start error on its step @card:EVT-004', { tag: '@ui' }, async () => {
        // Tags: @card:EVT-004 @ui @op:EventRegistration.saveEventDraft @negative
        // Given a coordinator in the New Event wizard on the About step
        // When the coordinator sets the end time before the start time and presses the blue button
        // Then the About step shows the message for "PW_Error_Shf_Ends_Before_Start" in plain words
        // And the wizard stays on the About step
    });

    test.fixme(
        'The wizard explains that an event needs a ticket type before publishing @card:EVT-004',
        { tag: '@ui' },
        async () => {
            // Tags: @card:EVT-004 @ui @op:EventRegistration.publishEvent @negative
            // Given a coordinator in the New Event wizard on the Review step with no ticket types
            // When the coordinator clicks Publish
            // Then the step shows the message for "PW_Error_Evt_No_Tickets" in plain words
            // And the event stays a Draft
        }
    );

    test.fixme(
        'The Events screen and New Event wizard work by keyboard alone @card:EVT-004',
        { tag: '@ui' },
        async () => {
            // Tags: @card:EVT-004 @ui @op:EventRegistration.listEvents @a11y
            // Given 200 Events in the fixtures
            // And a coordinator on the Events screen
            // When the coordinator uses only the keyboard to page, sort, and open New Event
            // Then every control is reachable with visible focus
            // And axe finds no WCAG 2.1 AA violations
        }
    );
});
