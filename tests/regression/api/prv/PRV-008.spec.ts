// Regression script for PRV-008 (API, through the Apex REST resources): Give or claim expenses.
// Skeleton written by tools/generators/regression from the @card:PRV-008 scenarios in
// score/acceptance/prv.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PRV-008 Give or claim expenses', () => {
    test.fixme('A volunteer opens the Give link @card:PRV-008', { tag: '@api' }, async () => {
        // Tags: @card:PRV-008 @api @ui @op:ProviderSlots.getGiveLink @op:ProviderSlots.submitMyExpenseClaim @public
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And the Donations slot uses the "Demo" adapter with the donation link "https://give.example.org/riverside"
        // And nobody is signed in to the portal
        // When the visitor opens the portal at "#/give-and-claims" and clicks Give
        // Then the portal called getGiveLink with no session field
        // And the Give button opens "https://give.example.org/riverside" in a new tab
    });

    test.fixme('A volunteer claims mileage with a receipt @card:PRV-008', { tag: '@api' }, async () => {
        // Tags: @card:PRV-008 @api @ui @op:ProviderSlots.getGiveLink @op:ProviderSlots.submitMyExpenseClaim @guest
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And Portwood Settings Stipends On is checked
        // And "Ava Reed" is signed in to the portal by magic link
        // When "Ava Reed" opens the portal at "#/give-and-claims", starts a mileage claim for 24 miles yesterday, adds the receipt photo "odometer.jpg", and clicks the blue button
        // Then the page thanks "Ava Reed" and shows the claim as submitted
        // And one Expense Claim is saved for "Ava Reed" with Category "Mileage", Miles 24, Status "Submitted", and a Receipt File ID
    });

    test.fixme('A claim without a receipt is refused @card:PRV-008', { tag: '@api' }, async () => {
        // Tags: @card:PRV-008 @api @ui @op:ProviderSlots.getGiveLink @op:ProviderSlots.submitMyExpenseClaim @guest @negative
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And Portwood Settings Stipends On is checked
        // And "Ava Reed" is signed in to the portal by magic link
        // When "Ava Reed" fills in an expense claim for 30.00 on "#/give-and-claims" with no receipt and clicks the blue button
        // Then the step shows "Something needs a fix. Check the answers marked in red." next to the receipt
        // And no Expense Claim is saved
    });
});
