// Regression script for PRV-009 (UI, through the screens): Review a background check result.
// Skeleton written by tools/generators/regression from the @card:PRV-009 scenarios in
// score/acceptance/prv.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PRV-009 Review a background check result', () => {
    test.fixme('A reviewer clears a result @card:PRV-009', { tag: '@ui' }, async () => {
        // Tags: @card:PRV-009 @api @ui @op:ProviderSlots.reviewBackgroundCheck
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And "Ben Ortiz" has a Background Check "BC-1" with Status "Needs Review"
        // And "Sam Safety" is signed in to Salesforce
        // When "Sam Safety" opens Background Check "BC-1" from the Background Checks list view, picks Clear in the review card, and clicks the blue button
        // Then the card shows "Clear" with today's date
        // And Background Check "BC-1" has Status "Clear" and Reviewed By "Sam Safety"
    });

    test.fixme('Not cleared needs a reason @card:PRV-009', { tag: '@ui' }, async () => {
        // Tags: @card:PRV-009 @api @ui @op:ProviderSlots.reviewBackgroundCheck @negative
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And "Ben Ortiz" has a Background Check "BC-1" with Status "Needs Review"
        // And "Sam Safety" is signed in to Salesforce
        // When "Sam Safety" opens Background Check "BC-1", picks Not cleared, leaves the reason blank, and clicks the blue button
        // Then the card asks for a reason in plain words next to the reason box
        // And Background Check "BC-1" still has Status "Needs Review"
    });

    test.fixme('Only the safety officer can review @card:PRV-009', { tag: '@ui' }, async () => {
        // Tags: @card:PRV-009 @ui @op:ProviderSlots.reviewBackgroundCheck
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And "Ben Ortiz" has a Background Check "BC-1" with Status "Needs Review"
        // And "Casey Coordinator" is signed in to Salesforce
        // When "Casey Coordinator" opens a page that holds the review card for "BC-1"
        // Then the card shows no Clear or Not cleared choices
        // And Background Check "BC-1" still has Status "Needs Review"
    });

    test.fixme('The review card shows refusals in plain words @card:PRV-009', { tag: '@ui' }, async () => {
        // Tags: @card:PRV-009 @ui @op:ProviderSlots.reviewBackgroundCheck @negative
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And these cases, each tried on its own:
        //   | labelKey                    | message                                          |
        //   | PW_Error_Not_Found          | We couldn't find that. It may have been removed. |
        //   | PW_Error_Prv_Waiting_Period | The waiting period isn't over yet.               |
        // And ProviderSlots.reviewBackgroundCheck is set to fail with the case's labelKey
        // When "Sam Safety" saves a review on Background Check "BC-1"
        // Then the card shows the case's message
    });

    test.fixme(
        'The review card links to the Console and passes accessibility checks @card:PRV-009',
        { tag: '@ui' },
        async () => {
            // Tags: @card:PRV-009 @ui @op:ProviderSlots.reviewBackgroundCheck @a11y
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // When "Sam Safety" opens Background Check "BC-1"
            // Then the "Open in Console" link points at "#/background-checks" for Background Check "BC-1"
            // And the card is usable by keyboard only and the sa11y check finds no violations
        }
    );
});
