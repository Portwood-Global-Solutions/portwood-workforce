// Regression script for INT-015 (API, through the Apex REST resources): Intake: rate limits a stranger can't burn for someone else, and one per person whatever the plus sign.
// Skeleton written by tools/generators/regression from the @card:INT-015 scenarios in
// score/acceptance/int.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe("INT-015 Intake: rate limits a stranger can't burn for someone else, and one per person whatever the plus sign", () => {
    test.fixme(
        "Sending someone's email to a closed form does not use up their applications @card:INT-015",
        { tag: '@api' },
        async () => {
            // Tags: @card:INT-015 @api @guest @security
            // Given Applications per Email per Day is 3
            // When a stranger sends "ava.reed@example.org" to a closed form 5 times
            // Then Ava can still send 3 applications to "Volunteer With Us" today
        }
    );

    test.fixme('Plus-addressing does not get around the per-email limit @card:INT-015', { tag: '@api' }, async () => {
        // Tags: @card:INT-015 @api @guest @security
        // Given Applications per Email per Day is 3
        // When the site guest applies as "ava+1@example.org", "AVA+2@Example.org", and "ava@example.org"
        // Then a fourth application as "ava+4@example.org" is refused with "PW_Error_Rate_Limited"
    });

    test.fixme(
        'A second application while one is waiting is flagged for a coordinator @card:INT-015',
        { tag: '@api' },
        async () => {
            // Tags: @card:INT-015 @api @guest
            // Given "Ava Reed" has a Submitted application on "Volunteer With Us"
            // When the site guest applies again as Ava on the same form
            // Then the usual thank-you comes back, and the new application is linked to Ava with Possible Duplicate checked
        }
    );
});
