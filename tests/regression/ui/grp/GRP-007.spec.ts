// Regression script for GRP-007 (UI, through the screens): Sign up your group or family.
// Skeleton written by tools/generators/regression from the @card:GRP-007 scenarios in
// score/acceptance/grp.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('GRP-007 Sign up your group or family', () => {
    test.fixme('A leader adds a family member @card:GRP-007', { tag: '@ui' }, async () => {
        // Tags: @card:GRP-007 @api @ui @op:Groups.getMyGroup @op:Groups.addMyGroupMembers @guest
        // Given a Volunteer Group "Rivera Family" led by "Maria Rivera"
        // And Maria is signed in to the portal
        // When Maria clicks My group, clicks Add member, enters "Leo Rivera" born 15 years ago as a minor, and saves
        // Then the page lists Leo as a minor whose waiver is not signed yet
        // And a Contact "Leo Rivera" with Guardian Maria and a Group Member record with Member Type "Minor" exist
    });

    test.fixme('A leader asks for a team day for 12 people @card:GRP-007', { tag: '@ui' }, async () => {
        // Tags: @card:GRP-007 @api @ui @op:Groups.requestTeamDay @guest @public
        // Given a Volunteer Group "Acme Logistics Team" of Group Type "Company Team" led by "Pat Morgan"
        // And Pat is signed in to the portal
        // When Pat clicks My group, clicks Ask for a team day, enters "Acme Logistics", 12 people, and two dates 30 and 37 days from today, and sends it
        // Then the page thanks Pat and says a coordinator will be in touch
        // And a Team Day Request for "Acme Logistics" with Headcount 12 and Status "New" exists
        // And the request body sent no session field
    });

    test.fixme('A member who is not a leader cannot add people @card:GRP-007', { tag: '@ui' }, async () => {
        // Tags: @card:GRP-007 @api @ui @op:Groups.getMyGroup @guest @negative
        // Given a Volunteer Group "Rivera Family" led by "Maria Rivera" with member "Carlos Rivera"
        // And Carlos is signed in to the portal
        // When Carlos clicks My group
        // Then the page shows the message for "PW_Error_Grp_Not_Leader" in plain words
        // And there is no Add member button
    });

    test.fixme(
        'The my group page explains that a child under 13 is added as a minor @card:GRP-007',
        { tag: '@ui' },
        async () => {
            // Tags: @card:GRP-007 @api @ui @op:Groups.addMyGroupMembers @guest @negative
            // Given a Volunteer Group "Rivera Family" led by "Maria Rivera"
            // And Maria is signed in to the portal
            // When Maria adds "Sofia Rivera" born 10 years ago as a member with an email address
            // Then the step shows the message for "PW_Error_Grp_Too_Young" in plain words
            // And Sofia is not added
        }
    );

    test.fixme(
        'The my group page sends a person with no session to Sign in @card:GRP-007',
        { tag: '@ui' },
        async () => {
            // Tags: @card:GRP-007 @ui @guest @negative @security
            // Given no session is stored in the browser
            // When someone opens the My group page
            // Then the Sign in page shows
            // And no signed-in operation is called
            // And when a later call answers 401, the stored session is cleared and Sign in shows
            // And the session never appears in a URL or a log line
        }
    );

    test.fixme(
        'The my group page works by keyboard, on a small phone, and zoomed in @card:GRP-007',
        { tag: '@ui' },
        async () => {
            // Tags: @card:GRP-007 @ui @guest @a11y
            // Given a Volunteer Group "Rivera Family" led by "Maria Rivera" with 20 members
            // And Maria is signed in to the portal
            // When Maria adds a member using only the keyboard, at 320 px wide and at 200% zoom
            // Then every control is reached with Tab and shows a visible focus ring
            // And nothing needs sideways scrolling
            // And axe finds no WCAG 2.1 AA violations
        }
    );
});
