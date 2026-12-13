// Regression script for PRV-007 (API, through the Apex REST resources): Pay stipends and expenses.
// Skeleton written by tools/generators/regression from the @card:PRV-007 scenarios in
// score/acceptance/prv.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PRV-007 Pay stipends and expenses', () => {
    test.fixme('An admin approves claims and builds a batch @card:PRV-007', { tag: '@api' }, async () => {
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

    test.fixme('The CSV totals match the batch @card:PRV-007', { tag: '@api' }, async () => {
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
});
