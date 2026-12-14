// Regression script for PLT-008 (API, through the Apex REST resources): Hours, event, engagement, and retention report folders are for staff only.
// Skeleton written by tools/generators/regression from the @card:PLT-008 scenarios in
// score/acceptance/plt.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PLT-008 Hours, event, engagement, and retention report folders are for staff only', () => {
    test.fixme(
        'Only staff can open the hours, event, engagement, and retention reports @card:PLT-008',
        { tag: '@api' },
        async () => {
            // Tags: @card:PLT-008 @api
            // Given a coordinator "Kim Diaz" in PW_All_Staff and a user "Una Unlisted" with no Portwood permission set group
            // When each looks for the Hours, Event, Engagement, and Retention report and dashboard folders
            // Then "Kim Diaz" can open all eight folders and run the reports, but not change the folders
            // And "Una Unlisted" sees none of them
        }
    );
});
