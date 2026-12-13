// Regression script for PRV-006 (API, through the Apex REST resources): Run background checks.
// Skeleton written by tools/generators/regression from the @card:PRV-006 scenarios in
// score/acceptance/prv.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PRV-006 Run background checks', () => {
    test.fixme(
        'A safety officer requests checks for two people with consent @card:PRV-006',
        { tag: '@api' },
        async () => {
            // Tags: @card:PRV-006 @api @ui @op:ProviderSlots.listBackgroundChecks @op:ProviderSlots.requestBackgroundChecks @op:ProviderSlots.reviewBackgroundCheck
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // And the Background Checks slot uses the "Demo" adapter
            // And volunteers "Ben Ortiz" and "Cy Lane" each with a signed background check Authorization Form
            // And "Sam Safety" is signed in to the Console
            // When "Sam Safety" opens the Console at "#/background-checks", starts Request checks, picks "Ben Ortiz" and "Cy Lane", picks the package "Standard County", and clicks the blue button on the review step
            // Then the list shows both people with status "Requested"
            // And 2 Provider Request events with Slot "Background Check" were published
            // And after the Demo adapter answers, the list shows both people with a result
        }
    );

    test.fixme('A person without consent is refused @card:PRV-006', { tag: '@api' }, async () => {
        // Tags: @card:PRV-006 @api @ui @op:ProviderSlots.listBackgroundChecks @op:ProviderSlots.requestBackgroundChecks @op:ProviderSlots.reviewBackgroundCheck @negative
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And the Background Checks slot uses the "Demo" adapter
        // And "Ava Reed" has not signed a background check Authorization Form
        // And "Sam Safety" is signed in to the Console
        // When "Sam Safety" requests a check for "Ava Reed" on "#/background-checks"
        // Then the screen says "Ava Reed" must sign the consent form first and that the form was sent
        // And "Ava Reed" has a Background Check with Status "Consent Needed"
        // And no Provider Request event was published for "Ava Reed"
    });

    test.fixme('A result to review is cleared or not cleared @card:PRV-006', { tag: '@api' }, async () => {
        // Tags: @card:PRV-006 @api @ui @op:ProviderSlots.listBackgroundChecks @op:ProviderSlots.requestBackgroundChecks @op:ProviderSlots.reviewBackgroundCheck
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And "Ben Ortiz" has a Background Check "BC-1" with Status "Needs Review"
        // And "Cy Lane" has a Background Check "BC-2" with Status "Needs Review"
        // And "Sam Safety" is signed in to the Console
        // When "Sam Safety" opens "#/background-checks", clears "BC-1", and marks "BC-2" not cleared with the note "Starting the notice steps"
        // Then "BC-1" shows "Clear" and "BC-2" shows that the pre-adverse notice was sent with the date the waiting period ends
        // And Background Check "BC-1" has Status "Clear" and Reviewed By "Sam Safety"
        // And Background Check "BC-2" has Decision Note "Starting the notice steps"
    });
});
