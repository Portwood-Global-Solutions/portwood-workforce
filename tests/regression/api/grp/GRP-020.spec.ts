// Regression script for GRP-020 (API, through the Apex REST resources): Ship the group record page and a company page with the group members card.
// Skeleton written by tools/generators/regression from the @card:GRP-020 scenarios in
// score/acceptance/grp.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('GRP-020 Ship the group record page and a company page with the group members card', () => {
    test.fixme(
        'A group record shows the Members card once its page is active @card:GRP-020',
        { tag: '@api' },
        async () => {
            // Tags: @card:GRP-020 @api @ui
            // Given an admin has made "Portwood Volunteer Group" (PW_Volunteer_Group_Record_Page) the org default for Volunteer Group
            // And a coordinator
            // And a Volunteer Group "Rivera Family" led by "Maria Rivera"
            // When the coordinator opens "Rivera Family"
            // Then the page shows the Portwood Group Members card listing Maria
        }
    );

    test.fixme('A company record shows partner hours on the Members card @card:GRP-020', { tag: '@api' }, async () => {
        // Tags: @card:GRP-020 @api @ui
        // Given an admin has given Account the "Portwood Company" page (PW_Partner_Account_Record_Page)
        // And a company Account "Acme Logistics" with the Volunteer Group "Acme Logistics Team"
        // When a coordinator opens "Acme Logistics"
        // Then the page shows the Portwood Group Members card with this year's partner hours and match
    });
});
