// Regression script for INS-008 (API, through the Apex REST resources): Insights service: which parts are on, for the Console menu.
// Skeleton written by tools/generators/regression from the @card:INS-008 scenarios in
// score/acceptance/ins.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('INS-008 Insights service: which parts are on, for the Console menu', () => {
    test.fixme('Any Console user reads which parts are on @card:INS-008', { tag: '@api' }, async () => {
        // Tags: @card:INS-008 @api @op:Insights.getFeatureSwitches
        // Given Portwood Settings with Chapters On checked and Kiosk On unchecked
        // And a staff user "Erin Events" with the "Portwood Event Staff" permission set group
        // When "Erin Events" calls Insights.getFeatureSwitches
        // Then the answer has chapters enabled and kiosk not enabled
        // And it holds no other setting
    });
});
