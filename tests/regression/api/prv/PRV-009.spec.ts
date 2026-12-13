// Regression script for PRV-009 (API, through the Apex REST resources): Review a background check result.
// Skeleton written by tools/generators/regression from the @card:PRV-009 scenarios in
// score/acceptance/prv.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PRV-009 Review a background check result', () => {
    test.fixme('A reviewer clears a result @card:PRV-009', { tag: '@api' }, async () => {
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

    test.fixme('Not cleared needs a reason @card:PRV-009', { tag: '@api' }, async () => {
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
});
