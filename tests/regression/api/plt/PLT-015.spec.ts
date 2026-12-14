// Regression script for PLT-015 (API, through the Apex REST resources): Keep shift leads off Placements and event staff off Team Day Requests (A42).
// Skeleton written by tools/generators/regression from the @card:PLT-015 scenarios in
// score/acceptance/plt.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PLT-015 Keep shift leads off Placements and event staff off Team Day Requests (A42)', () => {
    test.fixme("A shift lead cannot read another lead's Placement @card:PLT-015", { tag: '@api' }, async () => {
        // Tags: @card:PLT-015 @api @security
        // Given Chapters is off
        // And "Leo Lead" and "Lee Lead" hold Portwood Shift Lead and are members of the PW_All_Staff group
        // And a Placement for "Ana Ruiz" with "Lee Lead" as Staff Supervisor, shared Read/Edit with PW_All_Staff for the reason All Staff
        // When Leo queries Placements in user mode, and opens Ana's Placement by its Id
        // Then Leo finds no Placement, and the record tells him he does not have access
        // And "Casey Coordinator" can still open and edit Ana's Placement
    });

    test.fixme(
        "Event staff cannot read or edit another event's Team Day Request @card:PLT-015",
        { tag: '@api' },
        async () => {
            // Tags: @card:PLT-015 @api @security
            // Given Chapters is on, and "Evan Events" holds Portwood Event Staff and is on the North chapter's staff
            // And a Team Day Request from "Acme Builders" for the "Spring Fun Run" event that other staff run, in the North chapter, shared Read/Edit with the North chapter's group and with PW_All_Staff
            // When Evan queries Team Day Requests in user mode, and saves a new Headcount on Acme's request
            // Then Evan finds no request, and the save is refused for lack of access
            // And "Casey Coordinator" can still open and edit Acme's request
        }
    );
});
