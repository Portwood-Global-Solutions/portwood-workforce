// Regression script for PRV-017 (API, through the Apex REST resources): Payouts: one batch per period, approved before anything is sent, and never paid twice.
// Skeleton written by tools/generators/regression from the @card:PRV-017 scenarios in
// score/acceptance/prv.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PRV-017 Payouts: one batch per period, approved before anything is sent, and never paid twice', () => {
    test.fixme(
        'A payout batch is built once per period and nothing is sent until it is approved @card:PRV-017',
        { tag: '@api' },
        async () => {
            // Tags: @card:PRV-017 @api @op:ProviderSlots.buildPayoutBatch @op:ProviderSlots.approvePayoutBatch @security
            // Given the Stipends slot uses the "Demo" adapter
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And "Ava Reed" has 2 approved Expense Claims last month for 12.00 and 18.00
            // When "Casey Coordinator" calls ProviderSlots.buildPayoutBatch for last month
            // Then the batch has Status "Draft", Covered Period of last month's first and last day, and a Payout of 30.00 for "Ava Reed"
            // And no Outgoing Provider Request is saved, and no PW_Provider_Request__e is published
            // When "Casey Coordinator" calls ProviderSlots.buildPayoutBatch for last month again, twice at the same moment
            // Then each call is refused with "PW_Error_Prv_Period_Taken", and there is still one batch for last month
            // And a staff user with the "Portwood Event Staff" permission set group who calls ProviderSlots.buildPayoutBatch is refused with "PW_Error_Not_Authorized"
        }
    );

    test.fixme(
        'Approving a batch sends its payouts and holds the ones over the yearly limit @card:PRV-017',
        { tag: '@api' },
        async () => {
            // Tags: @card:PRV-017 @api @op:ProviderSlots.approvePayoutBatch
            // Given the Stipends slot uses the "Demo" adapter
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a Draft Payout Batch "PB-2" with a Pending Payout of 30.00 for "Ava Reed" and a Pending Payout of 900.00 for "Ben Ortiz" with Over Yearly Limit checked
            // When "Casey Coordinator" calls ProviderSlots.approvePayoutBatch for "PB-2" with releaseOverLimit false
            // Then "PB-2" has Status "Approved", Approved By "Casey Coordinator", and Approved On now
            // And one Outgoing Provider Request with Action "Send" is saved, for "Ava Reed"'s Payout, and "Ben Ortiz"'s Payout stays Pending and unsent
            // When "Casey Coordinator" calls ProviderSlots.approvePayoutBatch for "PB-2" again
            // Then the call is refused with "PW_Error_Prv_Bad_Status_Change"
            // And for a second Draft batch with an Over Yearly Limit payout, releaseOverLimit true with no note is refused with "PW_Error_Prv_Needs_Note", and with a note sends every payout and keeps the note as Approval Note
        }
    );

    test.fixme(
        'Nothing is paid twice, and a failed payout is paid in the next batch @card:PRV-017',
        { tag: '@api' },
        async () => {
            // Tags: @card:PRV-017 @api @op:ProviderSlots.buildPayoutBatch @op:ProviderSlots.recordPayoutResults @security
            // Given the Stipends slot uses the "Demo" adapter
            // And a Stipend Rule "Event day flat" Per Shift 50 for Program "Events"
            // And "Ava Reed" attended one "Events" shift last month and "Ben Ortiz" attended one "Events" shift last month
            // And last month's batch was built and approved, with a Payout for each, and each attended Assignment points at its Payout in Stipend Paid In
            // When the payment tool records Paid for "Ava Reed"'s Payout and Failed for "Ben Ortiz"'s Payout
            // Then last month's batch has Status "Completed", not "Failed"
            // And "Ben Ortiz"'s Assignment no longer has a Stipend Paid In
            // When "Casey Coordinator" builds this month's batch
            // Then it pays "Ben Ortiz" 50.00 for last month's shift, and pays "Ava Reed" nothing for it
        }
    );

    test.fixme('Staff cannot change or delete a payout or a batch @card:PRV-017', { tag: '@api' }, async () => {
        // Tags: @card:PRV-017 @api @negative @security
        // Given a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a Completed Payout Batch "PB-3" with a Paid Payout of 30.00 for "Ava Reed"
        // When "Casey Coordinator" or "Adrian Admin" edits the Payout's Amount, Person, or Status, or the batch's Status, straight to the record
        // Then each save is refused for lack of access
        // When either deletes the Payout or the batch
        // Then each delete is refused for lack of access
        // And neither can create a Payout or a Payout Batch by hand
    });

    test.fixme('The payout CSV holds no request IDs @card:PRV-017', { tag: '@api' }, async () => {
        // Tags: @card:PRV-017 @api @op:ProviderSlots.exportPayoutCsv @security
        // Given a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And an approved Payout Batch "PB-4" with Payouts for "Ava Reed" and "Ben Ortiz", each with a Request ID
        // When "Casey Coordinator" calls ProviderSlots.exportPayoutCsv with the Id of "PB-4"
        // Then the CSV has a header row and 2 payout rows
        // And no Request ID or Correlation ID appears anywhere in the CSV
    });
});
