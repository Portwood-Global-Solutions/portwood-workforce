// Regression script for WVR-008 (API, through the Apex REST resources): Compliance report folders are for staff only.
// Skeleton written by tools/generators/regression from the @card:WVR-008 scenarios in
// score/acceptance/wvr.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('WVR-008 Compliance report folders are for staff only', () => {
    test.fixme('Only staff can open the compliance reports @card:WVR-008', { tag: '@api' }, async () => {
        // Tags: @card:WVR-008 @api
        // Given a coordinator "Kim Diaz" in PW_All_Staff and a user "Una Unlisted" with no Portwood permission set group
        // When each looks for the Compliance report and dashboard folders
        // Then "Kim Diaz" can open both folders and run the reports, but not change the folders
        // And "Una Unlisted" sees neither folder
    });
});
