// Regression script for SWP-007 (API, through the Apex REST resources): Swaps service: auto-fill offers only shifts the portal shows.
// Skeleton written by tools/generators/regression from the @card:SWP-007 scenarios in
// score/acceptance/swp.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('SWP-007 Swaps service: auto-fill offers only shifts the portal shows', () => {
    test.fixme('Auto-fill skips shifts the portal does not show @card:SWP-007', { tag: '@api' }, async () => {
        // Tags: @card:SWP-007 @api @op:Swaps.runAutoFill @system
        // Given auto-fill is turned on in Portwood Settings
        // And shifts with open spots in the next 72 hours: "Sunday Pantry" (its program and role show on the portal, Public), "Board Prep" (its program does not show on the portal), and "Donor Gala" (its role is Invite Only)
        // And Matching.scoreForShift ranks "Ana Ruiz" as a best-fit eligible volunteer for each of them
        // When the system runs auto-fill for the next 72 hours
        // Then Ana gets an "Open shift near you" email (PW_Open_Shift_Offer) about "Sunday Pantry" only
        // And the answer is 1, the number of shifts offered
    });

    test.fixme(
        'Auto-fill never asks Messaging for more than 200 emails in one call @card:SWP-007',
        { tag: '@api' },
        async () => {
            // Tags: @card:SWP-007 @api @op:Swaps.runAutoFill @system @bulk
            // Given auto-fill is turned on in Portwood Settings, and People per Coverage Round is 30
            // And 10 shifts in the next 72 hours with open spots, each with at least 30 best-fit eligible volunteers
            // When PW_AutoFillJob runs
            // Then each batch holds at most 6 shifts, the smaller of 50 and 200 divided by 30
            // And no Messaging.sendTemplated call carries more than 200 sends
            // And every one of the 10 shifts is offered, the ones that did not fit a batch in a later one
        }
    );
});
