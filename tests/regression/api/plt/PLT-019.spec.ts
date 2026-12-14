// Regression script for PLT-019 (API, through the Apex REST resources): A shared check before showing a lookup's parent fields.
// Skeleton written by tools/generators/regression from the @card:PLT-019 scenarios in
// score/acceptance/plt.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).
//
// The runner signs in as the org's admin, who reads payouts like "Casey Coordinator" and every
// Contact, so through the API this script proves the readable half: getPayoutBatch, which answers
// through PW_ReadableRecords, keeps every row and every name the caller can open. The hidden half (a
// person Casey cannot open has a blank name) needs a second signed-in user, so it is proved in
// PW_ReadableRecordsTest.rtAHiddenParentShowsNoName and PW_ProviderSlotsBatchesServiceTest, which sign
// in as Casey. A payout batch is never inserted by hand (A32): the org's own batches stand in.

import { apexRest, expect, test } from '../../lib/fixtures.ts';
import type { OrgApi } from '../../../journeys/lib/org-auth.ts';

const NO_PAYOUTS =
    'The org has no payout batch with payouts yet: build one with ProviderSlots.buildPayoutBatch (PRV-017)';

interface PayoutLine {
    payoutId: string;
    contactName: string | null;
}

interface BatchDetail {
    payouts: PayoutLine[];
}

interface PayoutRow {
    Id: string;
    PW_Payout_Batch__c: string;
    PW_Contact__r: { Name: string } | null;
}

async function query<T>(api: OrgApi, soql: string): Promise<T[]> {
    const response = await api.request.get(`/services/data/v${api.apiVersion}/query`, { params: { q: soql } });
    const text = await response.text();
    expect(response.status(), `query answered: ${text.slice(0, 300)}`).toBe(200);
    return (JSON.parse(text) as { records: T[] }).records;
}

test.describe("PLT-019 A shared check before showing a lookup's parent fields", () => {
    test(
        'A coordinator sees the names only of people they can open @card:PLT-019',
        { tag: '@api' },
        async ({ orgApi: api }) => {
            // Tags: @card:PLT-019 @api @security
            // Given a coordinator "Casey Coordinator" who can read Payouts but not the Contact "Hidden Person"
            // And a Payout for "Hidden Person" and one for "Ana Ruiz", whom Casey can read
            // (the runner's admin reads every person; see the header)
            const first = await query<PayoutRow>(
                api,
                'SELECT PW_Payout_Batch__c FROM PW_Payout__c ORDER BY Id LIMIT 1'
            );
            test.fixme(first.length === 0, NO_PAYOUTS);
            const batchId = first[0].PW_Payout_Batch__c;
            const rows = await query<PayoutRow>(
                api,
                `SELECT Id, PW_Contact__r.Name FROM PW_Payout__c WHERE PW_Payout_Batch__c = '${batchId}' ORDER BY Id LIMIT 200`
            );

            // When an operation that lists those Payouts answers Casey through PW_ReadableRecords
            const response = await api.request.post(apexRest('console/provider-slots/getPayoutBatch'), {
                data: { batchId, afterPayoutId: null, filter: 'All' }
            });
            const text = await response.text();
            expect(response.status(), `getPayoutBatch answered: ${text.slice(0, 400)}`).toBe(200);
            const detail = JSON.parse(text) as BatchDetail;

            // Then Ana's row has her name and Hidden Person's row has a blank name
            // (every person here is one the caller can open, so every name shows)
            // And both rows come back
            expect(
                detail.payouts.map((line) => line.payoutId),
                'Every row comes back'
            ).toEqual(rows.map((row) => row.Id));
            for (const [i, line] of detail.payouts.entries()) {
                expect(line.contactName, 'A person the caller can open has a name').toBe(
                    rows[i].PW_Contact__r?.Name ?? null
                );
            }
        }
    );
});
