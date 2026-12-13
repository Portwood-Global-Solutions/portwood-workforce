// Regression script for GRP-008 (UI, through the screens): Track hours for school or court.
// Skeleton written by tools/generators/regression from the @card:GRP-008 scenarios in
// score/acceptance/grp.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('GRP-008 Track hours for school or court', () => {
    test.fixme('A student sees 30 of 40 hours done @card:GRP-008', { tag: '@ui' }, async () => {
        // Tags: @card:GRP-008 @api @ui @op:Groups.listMyServiceRequirements @guest
        // Given "Jordan Lee" has a "School" requirement of 40 hours with 30 Approved hours tied to it
        // And Jordan is signed in to the portal
        // When Jordan clicks Required hours
        // Then the page shows 30 of 40 hours done, with a progress bar that also says it in words
        // And the Ask for a letter button is not offered
    });

    test.fixme('A finished requirement can ask for a letter @card:GRP-008', { tag: '@ui' }, async () => {
        // Tags: @card:GRP-008 @api @ui @op:Groups.listMyServiceRequirements @op:Groups.requestVerificationLetter @guest
        // Given "Jordan Lee" has a "School" requirement of 40 hours with 40 Approved hours tied to it
        // And a document provider is installed
        // And Jordan is signed in to the portal
        // When Jordan clicks Required hours and taps Ask for a letter
        // Then the page saves the letter PDF from the answer and shows a Download letter button to save it again
        // And the requirement shows status "Met"
    });

    test.fixme('A letter request before the target is met is refused @card:GRP-008', { tag: '@ui' }, async () => {
        // Tags: @card:GRP-008 @api @ui @op:Groups.requestVerificationLetter @guest @negative
        // Given "Jordan Lee" has a "School" requirement of 40 hours with 30 Approved and 10 Pending hours
        // And Jordan is signed in to the portal with the Required hours page open
        // When the letter request is sent for that requirement anyway, as from a page loaded before the hours changed
        // Then the page shows the message for "PW_Error_Grp_No_Letter_Yet" in plain words
        // And no Download letter button appears
    });

    test.fixme(
        'The required hours page explains a missing document provider @card:GRP-008',
        { tag: '@ui' },
        async () => {
            // Tags: @card:GRP-008 @api @ui @op:Groups.requestVerificationLetter @guest @negative
            // Given "Jordan Lee" has a "School" requirement of 40 hours with 40 Approved hours
            // And no document provider is installed
            // And Jordan is signed in to the portal
            // When Jordan taps Ask for a letter
            // Then the page shows the message for "PW_Error_Rec_No_Document_Provider" in plain words
        }
    );

    test.fixme(
        'The required hours page sends a person with no session to Sign in @card:GRP-008',
        { tag: '@ui' },
        async () => {
            // Tags: @card:GRP-008 @ui @guest @negative @security
            // Given no session is stored in the browser
            // When someone opens the Required hours page
            // Then the Sign in page shows
            // And no signed-in operation is called
            // And when a later call answers 401, the stored session is cleared and Sign in shows
            // And the session never appears in a URL or a log line
        }
    );

    test.fixme(
        'The required hours page works by keyboard, on a small phone, and zoomed in @card:GRP-008',
        { tag: '@ui' },
        async () => {
            // Tags: @card:GRP-008 @ui @guest @a11y
            // Given "Jordan Lee" has 3 service requirements
            // And Jordan is signed in to the portal
            // When Jordan asks for a letter using only the keyboard, at 320 px wide and at 200% zoom
            // Then every control is reached with Tab and shows a visible focus ring
            // And nothing needs sideways scrolling
            // And axe finds no WCAG 2.1 AA violations
        }
    );
});
