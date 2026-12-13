// Regression script for EVT-010 (API, through the Apex REST resources): Event registration service: waitlist place and sold out.
// Skeleton written by tools/generators/regression from the @card:EVT-010 scenarios in
// score/acceptance/evt.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('EVT-010 Event registration service: waitlist place and sold out', () => {
    test.fixme('Joining the waitlist answers the place in line @card:EVT-010', { tag: '@api' }, async () => {
        // Tags: @card:EVT-010 @api @op:EventRegistration.registerMe @guest
        // Given a Published Event "Spring Fun Run" with Capacity 2, Waitlist checked, 2 Registered seats, and one person already waiting
        // And Portwood Settings has Waitlists On checked
        // And Ana is signed in to the portal
        // When Ana books one "Adult" ticket for herself with joinWaitlist true
        // Then the answer has status "Waitlisted" and waitlistPosition 2
    });

    test.fixme(
        'A sold-out public booking is refused when the guest did not ask to wait @card:EVT-010',
        { tag: '@api' },
        async () => {
            // Tags: @card:EVT-010 @api @op:EventRegistration.registerPublic @public @negative
            // Given a Published Event "Spring Fun Run" with Ticket Type "Adult" with Capacity 2 and 2 sold
            // And no session
            // When anyone books one "Adult" ticket with email "noa.park@example.org" and joinWaitlist false
            // Then the call is refused with "PW_Error_Evt_Sold_Out" and status 400
            // And no Contact, Registration, or Message is created
            // And a known volunteer's email gets the same answer
        }
    );
});
