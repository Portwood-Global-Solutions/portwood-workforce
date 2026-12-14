// Regression script for PRV-018 (API, through the Apex REST resources): Approve a payout batch before it is paid.
// Skeleton written by tools/generators/regression from the @card:PRV-018 scenarios in
// score/acceptance/prv.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).
//
// The calls the Approve batch screen makes, in its order: the batch list (listPayoutBatches), the batch
// (getPayoutBatch), then approvePayoutBatch. The runner signs in as the org's admin, who holds
// PW_Manage_Payouts like "Casey Coordinator". A batch is never inserted by hand (A32), so "PB-5" is built
// with buildPayoutBatch from the sample data's approved claims, for a period no batch has covered yet.

import type { APIResponse } from '@playwright/test';
import { apexRest, expect, test } from '../../lib/fixtures.ts';
import type { OrgApi } from '../../../journeys/lib/org-auth.ts';

const SLOT = 'Stipend';
const NEEDS_SAMPLE_DATA =
    'No approved claims or attended shifts in the sample data: reloading it with the guard triggers on needs SET-017 (the scratch-only seed loader)';

interface BatchView {
    batchId: string;
    payouts: number;
    overYearLimit: number;
    status: string;
}

interface BatchDetail {
    batch: BatchView;
    canManage: boolean;
    payouts: { payoutId: string; overYearLimit: boolean }[];
    nextPayoutId: string | null;
}

async function query<T>(api: OrgApi, soql: string): Promise<T[]> {
    const response = await api.request.get(`/services/data/v${api.apiVersion}/query`, { params: { q: soql } });
    const text = await response.text();
    expect(response.status(), `query answered: ${text.slice(0, 300)}`).toBe(200);
    return (JSON.parse(text) as { records: T[] }).records;
}

function consoleCall(api: OrgApi, operation: string, body: object = {}): Promise<APIResponse> {
    return api.request.post(apexRest(`console/provider-slots/${operation}`), { data: body });
}

async function consoleOk<T>(api: OrgApi, operation: string, body: object = {}): Promise<T> {
    const response = await consoleCall(api, operation, body);
    const text = await response.text();
    expect(response.status(), `${operation} answered: ${text.slice(0, 400)}`).toBe(200);
    return JSON.parse(text) as T;
}

/** Picks the Demo adapter for a slot with configureSlot and waits for the metadata deployment. */
async function useDemo(api: OrgApi): Promise<void> {
    const kindOf = async () =>
        (await consoleOk<{ slot: string; adapterKind: string }[]>(api, 'getSlotStatuses')).find(
            (row) => row.slot === SLOT
        )?.adapterKind;
    if ((await kindOf()) === 'Demo') {
        return;
    }
    await consoleOk(api, 'configureSlot', {
        input: { slot: SLOT, adapterKind: 'Demo', adapterName: null, giveUrl: null }
    });
    await expect.poll(kindOf, { timeout: 120_000, intervals: [2_000, 3_000, 5_000] }).toBe('Demo');
}

function day(value: Date): string {
    return value.toISOString().slice(0, 10);
}

/** A period ending on the last day of last month, starting on the first day no batch has used with that end. */
async function freshPeriod(api: OrgApi): Promise<{ startDate: string; endDate: string }> {
    const now = new Date();
    const end = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), 0));
    const used = new Set(
        (
            await query<{ PW_Covered_Period__c: string }>(
                api,
                `SELECT PW_Covered_Period__c FROM PW_Payout_Batch__c WHERE PW_Period_End__c = ${day(end)}`
            )
        ).map((row) => row.PW_Covered_Period__c)
    );
    const start = new Date(Date.UTC(end.getUTCFullYear(), end.getUTCMonth(), 1));
    while (used.has(`${day(start)}/${day(end)}`)) {
        start.setUTCDate(start.getUTCDate() + 1);
    }
    expect(start <= end, 'A free period last month').toBe(true);
    return { startDate: day(start), endDate: day(end) };
}

test.describe('PRV-018 Approve a payout batch before it is paid', () => {
    test(
        'A coordinator approves a payout batch and it is sent @card:PRV-018',
        { tag: '@api' },
        async ({ orgApi: api }) => {
            // Tags: @card:PRV-018 @api @ui @op:ProviderSlots.approvePayoutBatch
            // Given the Stipends slot uses the "Demo" adapter
            await useDemo(api);
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // (the runner's admin; see the header)
            // And a Draft Payout Batch "PB-5" with Pending Payouts for "Ava Reed" and "Ben Ortiz"
            const built = await consoleOk<BatchView>(api, 'buildPayoutBatch', { range: await freshPeriod(api) });

            // And "Casey Coordinator" is signed in to the Console
            // When "Casey Coordinator" opens the Console at "#/stipends/batches", opens "PB-5", and clicks the blue Approve and send button, and confirms
            const drafts = await consoleOk<BatchView[]>(api, 'listPayoutBatches', { statuses: ['Draft'] });
            expect(
                drafts.map((batch) => batch.batchId),
                'The new batch is on the list'
            ).toContain(built.batchId);
            const pb5 = await consoleOk<BatchDetail>(api, 'getPayoutBatch', { batchId: built.batchId });
            expect(pb5.canManage, 'Approve shows').toBe(true);
            expect(pb5.batch.status, 'Not sent yet').toBe('Draft');
            const approved = await consoleOk<BatchView>(api, 'approvePayoutBatch', {
                batchId: built.batchId,
                overLimit: 'Hold',
                note: null
            });

            // Then the batch shows as Approved, in words and with an icon
            expect(approved.status, 'Approved').toBe('Approved');
            const reread = await consoleOk<BatchDetail>(api, 'getPayoutBatch', { batchId: built.batchId });
            expect(reread.batch.status, 'Read back as Approved').toBe('Approved');
            const again = await consoleCall(api, 'approvePayoutBatch', {
                batchId: built.batchId,
                overLimit: 'Hold',
                note: null
            });
            expect(again.status(), 'A second approval is refused').toBe(400);

            // And ProviderSlots.approvePayoutBatch was called once, and 2 Outgoing Provider Requests with Action "Send" are saved
            test.fixme(built.payouts === 0, NEEDS_SAMPLE_DATA);
            const payouts = await query<{ Id: string; PW_Over_Year_Limit__c: boolean }>(
                api,
                `SELECT Id, PW_Over_Year_Limit__c FROM PW_Payout__c WHERE PW_Payout_Batch__c = '${built.batchId}'`
            );
            const sent = payouts.filter((payout) => !payout.PW_Over_Year_Limit__c);
            const requests = await query<{ PW_Action__c: string }>(
                api,
                'SELECT PW_Action__c FROM PW_Provider_Outbox__c WHERE PW_Record_Id__c IN (' +
                    payouts.map((payout) => `'${payout.Id}'`).join(',') +
                    ')'
            );
            expect(requests.length, 'One request per payout sent').toBe(sent.length);
            expect(
                requests.every((request) => request.PW_Action__c === 'Send'),
                'Each a Send request'
            ).toBe(true);
        }
    );
});
