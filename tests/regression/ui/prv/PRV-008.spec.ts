// Regression script for PRV-008 (UI, through the screens): Give or claim expenses.
// Skeleton written by tools/generators/regression from the @card:PRV-008 scenarios in
// score/acceptance/prv.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PRV-008 Give or claim expenses', () => {
    test.fixme('A volunteer opens the Give link @card:PRV-008', { tag: '@ui' }, async () => {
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

    test.fixme('A volunteer claims mileage with a receipt @card:PRV-008', { tag: '@ui' }, async () => {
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

    test.fixme('A claim without a receipt is refused @card:PRV-008', { tag: '@ui' }, async () => {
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

    test.fixme('The Give button is hidden when the donation slot is off @card:PRV-008', { tag: '@ui' }, async () => {
        // Tags: @card:PRV-008 @ui @op:ProviderSlots.getGiveLink @op:ProviderSlots.submitMyExpenseClaim @public
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And the Donations slot has no active adapter
        // When the visitor opens the portal at "#/give-and-claims"
        // Then no Give button is shown
    });

    test.fixme('The claim form sends a signed-out person to Sign in @card:PRV-008', { tag: '@ui' }, async () => {
        // Tags: @card:PRV-008 @ui @op:ProviderSlots.getGiveLink @op:ProviderSlots.submitMyExpenseClaim @guest
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And nobody is signed in to the portal
        // When the visitor opens the claim form on "#/give-and-claims"
        // Then the page shows Sign in for the claim form
        // And no signed-in operation was called
    });

    test.fixme('A 401 answer on the claims page clears the session @card:PRV-008', { tag: '@ui' }, async () => {
        // Tags: @card:PRV-008 @ui @op:ProviderSlots.getGiveLink @op:ProviderSlots.submitMyExpenseClaim @guest @security
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And "Ava Reed" is signed in to the portal by magic link
        // And her Portal Session is revoked
        // When "Ava Reed" submits a mileage claim on "#/give-and-claims"
        // Then the stored session is cleared and the page shows Sign in
        // And the session key appeared only in POST bodies, never in a URL or a log line
    });

    test.fixme('The claims page shows refusals in plain words @card:PRV-008', { tag: '@ui' }, async () => {
        // Tags: @card:PRV-008 @ui @op:ProviderSlots.submitMyExpenseClaim @guest @negative @security
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And "Ava Reed" is signed in to the portal by magic link
        // And these cases, each tried on its own:
        //   | labelKey                | message                                                                           |
        //   | PW_Error_Not_Authorized | You can't do that. Sign in again, or ask a coordinator for access.                |
        //   | PW_Error_Validation     | Something needs a fix. Check the answers marked in red.                           |
        //   | PW_Error_Feature_Off    | This part of Portwood is turned off. An admin can turn it on in Portwood Settings. |
        // And ProviderSlots.submitMyExpenseClaim is set to fail with the case's labelKey
        // When "Ava Reed" submits a claim on "#/give-and-claims"
        // Then the step shows the case's message
    });

    test.fixme(
        'The give and claims page works on a small screen and by keyboard @card:PRV-008',
        { tag: '@ui' },
        async () => {
            // Tags: @card:PRV-008 @ui @op:ProviderSlots.getGiveLink @op:ProviderSlots.submitMyExpenseClaim @guest @a11y
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // And "Ava Reed" is signed in to the portal by magic link
            // When "Ava Reed" opens "#/give-and-claims" at 320 px wide with the browser zoomed to 200% and uses only the keyboard
            // Then every control is reachable with visible focus and nothing is cut off
            // And axe finds no WCAG 2.1 AA violations
        }
    );
});
