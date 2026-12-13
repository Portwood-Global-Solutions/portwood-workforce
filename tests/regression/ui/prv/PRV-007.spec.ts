// Regression script for PRV-007 (UI, through the screens): Pay stipends and expenses.
// Skeleton written by tools/generators/regression from the @card:PRV-007 scenarios in
// score/acceptance/prv.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PRV-007 Pay stipends and expenses', () => {
    test.fixme('An admin approves claims and builds a batch @card:PRV-007', { tag: '@ui' }, async () => {
        // Tags: @card:PRV-007 @api @ui @op:ProviderSlots.buildPayoutBatch @op:ProviderSlots.decideExpenseClaims @op:ProviderSlots.exportPayoutCsv @op:ProviderSlots.listExpenseClaims
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And the Stipends slot uses the "Demo" adapter
        // And "Ava Reed" and "Ben Ortiz" each have a Submitted Expense Claim last month for 20.00
        // And "Adrian Admin" is signed in to the Console
        // When "Adrian Admin" opens the Console at "#/stipends", selects both claims, clicks Approve, then builds a payout batch for last month and clicks the blue button on the review step
        // Then the screen shows a batch with 2 payouts totaling 40.00
        // And both Expense Claims have Status "Approved" and point at a Payout in the new Payout Batch
    });

    test.fixme('A claim over the limit needs a note @card:PRV-007', { tag: '@ui' }, async () => {
        // Tags: @card:PRV-007 @ui @op:ProviderSlots.buildPayoutBatch @op:ProviderSlots.decideExpenseClaims @op:ProviderSlots.exportPayoutCsv @op:ProviderSlots.listExpenseClaims
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And the Portwood Settings Yearly Stipend Limit is 600.00
        // And "Ava Reed" has been paid 590.00 this year and has a Submitted Expense Claim for 20.00
        // And "Adrian Admin" is signed in to the Console
        // When "Adrian Admin" tries to approve "Ava Reed"'s claim on "#/stipends" without a note
        // Then the step shows "This puts them over the yearly stipend limit. Add a note to approve it."
        // And the claim keeps Status "Submitted" until a note is given
        // And after "Adrian Admin" adds the note "Board approved" and approves, the claim has Status "Approved" and Decision Note (PW_Decision_Note__c) "Board approved"
    });

    test.fixme('The CSV totals match the batch @card:PRV-007', { tag: '@ui' }, async () => {
        // Tags: @card:PRV-007 @api @ui @op:ProviderSlots.buildPayoutBatch @op:ProviderSlots.decideExpenseClaims @op:ProviderSlots.exportPayoutCsv @op:ProviderSlots.listExpenseClaims
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And a Payout Batch "PB-1" with 3 Payouts totaling 75.50
        // And "Adrian Admin" is signed in to the Console
        // When "Adrian Admin" opens "PB-1" on "#/stipends" and downloads the CSV
        // Then the downloaded CSV has 3 payout rows whose amounts add up to 75.50
        // And the batch on the screen shows the total 75.50
    });

    test.fixme('The stipends screen shows refusals in plain words @card:PRV-007', { tag: '@ui' }, async () => {
        // Tags: @card:PRV-007 @ui @op:ProviderSlots.buildPayoutBatch @op:ProviderSlots.decideExpenseClaims @op:ProviderSlots.exportPayoutCsv @negative
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And "Adrian Admin" is signed in to the Console
        // And these cases, each tried on its own:
        //   | operation           | labelKey                    | action               | message                                                              |
        //   | decideExpenseClaims | PW_Error_Too_Many           | approves claims      | That is too many at once. Pick 200 or fewer and try again.           |
        //   | buildPayoutBatch    | PW_Error_Validation         | builds a batch       | Something needs a fix. Check the answers marked in red.              |
        //   | buildPayoutBatch    | PW_Error_Prv_Slot_Not_Ready | builds a batch       | This provider isn't set up yet. Finish the Plug in a provider steps. |
        //   | exportPayoutCsv     | PW_Error_Not_Found          | downloads the CSV    | We couldn't find that. It may have been removed.                     |
        // And ProviderSlots.the case's operation is set to fail with the case's labelKey
        // When "Adrian Admin" the case's action on "#/stipends"
        // Then the step shows the case's message
    });

    test.fixme('The expense claims list stays usable with 200 claims @card:PRV-007', { tag: '@ui' }, async () => {
        // Tags: @card:PRV-007 @ui @op:ProviderSlots.buildPayoutBatch @op:ProviderSlots.decideExpenseClaims @op:ProviderSlots.exportPayoutCsv @op:ProviderSlots.listExpenseClaims @bulk @a11y
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And listExpenseClaims returns 200 ExpenseClaimViews
        // When "Adrian Admin" opens the Console at "#/stipends"
        // Then the list is paged, sortable, and every row is reachable by keyboard
    });

    test.fixme('The stipends screen works by keyboard only @card:PRV-007', { tag: '@ui' }, async () => {
        // Tags: @card:PRV-007 @ui @op:ProviderSlots.buildPayoutBatch @op:ProviderSlots.decideExpenseClaims @op:ProviderSlots.exportPayoutCsv @op:ProviderSlots.listExpenseClaims @a11y
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // When "Adrian Admin" opens the Console at "#/stipends" and uses only the keyboard
        // Then every control is reachable with visible focus
        // And axe finds no WCAG 2.1 AA violations
    });
});
