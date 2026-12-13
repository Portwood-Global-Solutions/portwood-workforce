// Regression script for MSG-009 (API, through the Apex REST resources): Messaging service: email greeting and footer labels.
// Skeleton written by tools/generators/regression from the @card:MSG-009 scenarios in
// score/acceptance/msg.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('MSG-009 Messaging service: email greeting and footer labels', () => {
    test.fixme(
        "Every email has a greeting and a footer in the person's language @card:MSG-009",
        { tag: '@api' },
        async () => {
            // Tags: @card:MSG-009 @api @op:Messaging.sendTemplated @system
            // Given volunteers "Ava Reed" with Preferred Language "en_US" and "Eva Ruiz" with Preferred Language "es"
            // When the system sends PW_Shift_Reminder to both
            // Then Ava's email starts with the English greeting with "Ava" and ends with the English footer and its unsubscribe link
            // And Eva's email has the Spanish greeting and footer
            // And no greeting or footer text is written in Apex; each comes from a custom label
        }
    );
});
