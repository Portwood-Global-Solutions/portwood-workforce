// Regression script for GRP-019 (API, through the Apex REST resources): Groups service: someone else's requirement is Not Found, and a finished one shows as Met.
// Skeleton written by tools/generators/regression from the @card:GRP-019 scenarios in
// score/acceptance/grp.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe("GRP-019 Groups service: someone else's requirement is Not Found, and a finished one shows as Met", () => {
    test.fixme(
        'A requirement whose approved hours reach its target answers Met @card:GRP-019',
        { tag: '@api' },
        async () => {
            // Tags: @card:GRP-019 @api @op:Groups.listServiceRequirements
            // Given a coordinator
            // And "Sam Patel" has a "Court Ordered" requirement of 20 hours, saved with Status "Active", with 22 Approved hours tied to it
            // When the coordinator lists Sam's service requirements
            // Then the requirement answers status "Met", letterReady true, and no pace
            // And its saved Status is still "Active" until the letter is made
        }
    );

    test.fixme(
        'A requirement past its due date short of its target answers Overdue @card:GRP-019',
        { tag: '@api' },
        async () => {
            // Tags: @card:GRP-019 @api @op:Groups.listServiceRequirements
            // Given a coordinator
            // And "Jordan Lee" has a "School" requirement of 40 hours due yesterday with 12 Approved hours
            // And a "Scholarship" requirement of 10 hours saved with Status "Closed" with 2 Approved hours
            // When the coordinator lists Jordan's service requirements
            // Then the first answers status "Overdue" with no pace, and the second "Closed"
        }
    );

    test.fixme(
        "Someone else's requirement looks the same as a missing one and keeps the volunteer signed in @card:GRP-019",
        { tag: '@api' },
        async () => {
            // Tags: @card:GRP-019 @api @op:Groups.requestVerificationLetter @guest @negative @security
            // Given "Sam Patel" has a "Court Ordered" requirement of 20 hours with 20 Approved hours
            // And a requirement of Jordan's that was deleted
            // And a document provider is installed
            // And "Jordan Lee" is signed in to the portal
            // When Jordan asks for the verification letter for Sam's requirement and for the deleted one
            // Then both calls are refused with "PW_Error_Not_Found", status 404, and the same message
            // And Jordan's session still works
            // And no ContentVersion is created
        }
    );
});
