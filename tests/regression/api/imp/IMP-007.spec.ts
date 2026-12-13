// Regression script for IMP-007 (API, through the Apex REST resources): Impact report folders are for staff only.
// Skeleton written by tools/generators/regression from the @card:IMP-007 scenarios in
// score/acceptance/imp.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('IMP-007 Impact report folders are for staff only', () => {
    test.fixme('Only staff can open the impact reports @card:IMP-007', { tag: '@api' }, async () => {
        // Tags: @card:IMP-007 @api
        // Given a coordinator "Kim Diaz" in PW_All_Staff and a user "Una Unlisted" with no Portwood permission set group
        // When each looks for the Impact report and dashboard folders
        // Then "Kim Diaz" can open both folders and run the reports, but not change the folders
        // And "Una Unlisted" sees neither folder
    });
});
