// Regression script for GRP-008 (API, through the Apex REST resources): Track hours for school or court.
// Skeleton written by tools/generators/regression from the @card:GRP-008 scenarios in
// score/acceptance/grp.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('GRP-008 Track hours for school or court', () => {
    test.fixme('A student sees 30 of 40 hours done @card:GRP-008', { tag: '@api' }, async () => {
        // Tags: @card:GRP-008 @api @ui @op:Groups.listMyServiceRequirements @guest
        // Given "Jordan Lee" has a "School" requirement of 40 hours with 30 Approved hours tied to it
        // And Jordan is signed in to the portal
        // When Jordan clicks Required hours
        // Then the page shows 30 of 40 hours done, with a progress bar that also says it in words
        // And the Ask for a letter button is not offered
    });

    test.fixme('A finished requirement can ask for a letter @card:GRP-008', { tag: '@api' }, async () => {
        // Tags: @card:GRP-008 @api @ui @op:Groups.listMyServiceRequirements @op:Groups.requestVerificationLetter @guest
        // Given "Jordan Lee" has a "School" requirement of 40 hours with 40 Approved hours tied to it
        // And a document provider is installed
        // And Jordan is signed in to the portal
        // When Jordan clicks Required hours and taps Ask for a letter
        // Then the page saves the letter PDF from the answer and shows a Download letter button to save it again
        // And the requirement shows status "Met"
    });

    test.fixme('A letter request before the target is met is refused @card:GRP-008', { tag: '@api' }, async () => {
        // Tags: @card:GRP-008 @api @ui @op:Groups.requestVerificationLetter @guest @negative
        // Given "Jordan Lee" has a "School" requirement of 40 hours with 30 Approved and 10 Pending hours
        // And Jordan is signed in to the portal with the Required hours page open
        // When the letter request is sent for that requirement anyway, as from a page loaded before the hours changed
        // Then the page shows the message for "PW_Error_Grp_No_Letter_Yet" in plain words
        // And no Download letter button appears
    });

    test.fixme(
        'The required hours page explains a missing document provider @card:GRP-008',
        { tag: '@api' },
        async () => {
            // Tags: @card:GRP-008 @api @ui @op:Groups.requestVerificationLetter @guest @negative
            // Given "Jordan Lee" has a "School" requirement of 40 hours with 40 Approved hours
            // And no document provider is installed
            // And Jordan is signed in to the portal
            // When Jordan taps Ask for a letter
            // Then the page shows the message for "PW_Error_Rec_No_Document_Provider" in plain words
        }
    );
});
