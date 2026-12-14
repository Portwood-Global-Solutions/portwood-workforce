// Regression script for INT-016 (API, through the Apex REST resources): Intake: the form clock comes from the server, and the spam path looks like a real one.
// Skeleton written by tools/generators/regression from the @card:INT-016 scenarios in
// score/acceptance/int.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('INT-016 Intake: the form clock comes from the server, and the spam path looks like a real one', () => {
    test.fixme(
        'A form sent with a made-up start time is treated as automated @card:INT-016',
        { tag: '@api' },
        async () => {
            // Tags: @card:INT-016 @api @guest @security
            // Given Fastest Human Form is 8 seconds
            // When a script reads the form with getPublicForm and sends it 1 second later with startedAt set to two minutes ago
            // Then the usual thank-you comes back and nothing is saved
            // And the same submission with an altered formStamp, or none, saves nothing either
        }
    );

    test.fixme('The Apply page sends back the stamp it was given @card:INT-016', { tag: '@api' }, async () => {
        // Tags: @card:INT-016 @api @guest
        // Given a visitor opens the Apply page for "Volunteer With Us"
        // When they answer every question and press Send after 30 seconds
        // Then the application is saved, timed from the stamp getPublicForm gave the page
    });
});
