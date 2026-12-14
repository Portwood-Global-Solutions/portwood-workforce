// Regression script for PRV-007 (API, through the Apex REST resources): Pay stipends and expenses.
// Skeleton written by tools/generators/regression from the @card:PRV-007 scenarios in
// score/acceptance/prv.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { expect, test } from '../../lib/fixtures.ts';
import { consoleOk, query } from './prvSupport.ts';

// Filled in by PRV-010: the API half of the Stipends screen's scenarios. The screen half is in
// ui/prv/PRV-007.spec.ts. A test.fixme left here names the helper it waits for.

test.describe('PRV-007 Pay stipends and expenses', () => {
    test.fixme('An admin approves claims and builds a batch @card:PRV-007', { tag: '@api' }, async () => {
        // Not built yet: needs a setup helper for two Submitted Expense Claims from last month. Only the portal
        // makes claims (submitMyExpenseClaim), and the regression sample data's claims fall on random dates.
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

    test('The CSV totals match the batch @card:PRV-007', { tag: '@api' }, async ({ orgApi }) => {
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
        // A batch from the sample data, with payouts, stands in for PB-1.
        const [batch] = await query<{ Id: string }>(
            orgApi,
            'SELECT Id FROM PW_Payout_Batch__c WHERE Id IN (SELECT PW_Payout_Batch__c FROM PW_Payout__c) ORDER BY CreatedDate LIMIT 1'
        );
        expect(batch, 'the sample data has a batch with payouts').toBeTruthy();
        const rows = await query<{ PW_Amount__c: number }>(
            orgApi,
            `SELECT PW_Amount__c FROM PW_Payout__c WHERE PW_Payout_Batch__c = '${batch.Id}'`
        );
        const link = await consoleOk<{ contentVersionId: string }>(orgApi, 'exportPayoutCsv', { batchId: batch.Id });
        const file = await orgApi.request.get(
            `/services/data/v${orgApi.apiVersion}/sobjects/ContentVersion/${link.contentVersionId}/VersionData`
        );
        expect(file.status()).toBe(200);
        const lines = (await file.text()).trim().split(/\r?\n/);
        const amountAt = lines[0]
            .split(',')
            .map((cell) => cell.replace(/"/g, '').trim())
            .indexOf('Amount');
        expect(lines).toHaveLength(rows.length + 1);
        const csvCents = lines
            .slice(1)
            .reduce((sum, line) => sum + Math.round(Number(line.split(',')[amountAt].replace(/"/g, '')) * 100), 0);
        expect(csvCents).toBe(rows.reduce((sum, row) => sum + Math.round(row.PW_Amount__c * 100), 0));
    });
});
