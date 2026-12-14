// Regression script for PRV-021 (API, through the Apex REST resources): Find payout batches and read their payouts.
// Skeleton written by tools/generators/regression from the @card:PRV-021 scenarios in
// score/acceptance/prv.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).
//
// The runner signs in as the org's admin, who reads payout batches and holds PW_Manage_Payouts like
// "Casey Coordinator", so the admin stands in for Casey. Both operations only read, and a batch is
// never inserted by hand (A32), so the tests read the batches the org already has (built by
// ProviderSlots.buildPayoutBatch) and check each answer against the records. The exact fixtures (PB-1 to
// PB-3, a 250-payout PB-7, Eve signed in) are in PW_ProviderSlotsBatchesServiceTest, which can make
// them and sign in as any user.

import type { APIResponse } from '@playwright/test';
import { apexRest, expect, test } from '../../lib/fixtures.ts';
import type { OrgApi } from '../../../journeys/lib/org-auth.ts';

const PAGE_SIZE = 200;
const NO_BATCHES = 'The org has no payout batches yet: build one with ProviderSlots.buildPayoutBatch (PRV-017)';

interface BatchView {
    batchId: string;
    range: { startDate: string; endDate: string };
    payouts: number;
    total: number;
    overYearLimit: number;
    status: string;
}

interface PayoutLine {
    payoutId: string;
    contactName: string | null;
    amount: number;
    hours: number | null;
    status: string;
    overYearLimit: boolean;
}

interface BatchDetail {
    batch: BatchView;
    approvalNote: string | null;
    approvedByName: string | null;
    approvedOn: string | null;
    canManage: boolean;
    payouts: PayoutLine[];
    nextPayoutId: string | null;
}

interface BatchRow {
    Id: string;
    PW_Status__c: string;
    PW_Payout_Count__c: number;
    PW_Total_Amount__c: number | null;
}

interface RestError {
    labelKey: string;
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

async function expectRefused(response: APIResponse, status: number, labelKey: string): Promise<void> {
    const text = await response.text();
    expect(response.status(), text.slice(0, 300)).toBe(status);
    expect((JSON.parse(text) as RestError).labelKey).toBe(labelKey);
}

async function overLimitCounts(api: OrgApi): Promise<Map<string, number>> {
    const rows = await query<{ batchId: string; payouts: number }>(
        api,
        'SELECT PW_Payout_Batch__c batchId, COUNT(Id) payouts FROM PW_Payout__c ' +
            'WHERE PW_Over_Year_Limit__c = true GROUP BY PW_Payout_Batch__c'
    );
    return new Map(rows.map((row) => [row.batchId, row.payouts]));
}

function batchRows(api: OrgApi, where: string): Promise<BatchRow[]> {
    return query<BatchRow>(
        api,
        `SELECT Id, PW_Status__c, PW_Payout_Count__c, PW_Total_Amount__c FROM PW_Payout_Batch__c ${where} ` +
            'ORDER BY CreatedDate DESC, Id DESC LIMIT 50'
    );
}

test.describe('PRV-021 Find payout batches and read their payouts', () => {
    test('Staff find payout batches, newest first @card:PRV-021', { tag: '@api' }, async ({ orgApi: api }) => {
        // Tags: @card:PRV-021 @api @op:ProviderSlots.listPayoutBatches
        // Given a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // (the runner's admin; see the header)
        // And Payout Batches "PB-1" (Completed), "PB-2" (Approved), and "PB-3" (Draft), made in that order
        // The org's own batches stand in for them.
        const newest = await batchRows(api, '');
        test.fixme(newest.length === 0, NO_BATCHES);

        // When Casey calls ProviderSlots.listPayoutBatches with no statuses
        const all = await consoleOk<BatchView[]>(api, 'listPayoutBatches', { statuses: [] });

        // Then the answer lists PB-3, PB-2, and PB-1, in that order, each with its payouts, total, and over-limit count
        expect(
            all.map((view) => view.batchId),
            'Newest first, at most 50'
        ).toEqual(newest.map((row) => row.Id));
        const over = await overLimitCounts(api);
        for (const [i, view] of all.entries()) {
            expect(view.status, 'Its status').toBe(newest[i].PW_Status__c);
            expect(view.payouts, 'Its payouts').toBe(newest[i].PW_Payout_Count__c);
            expect(view.total, 'Its total').toBe(newest[i].PW_Total_Amount__c ?? 0);
            expect(view.overYearLimit, 'Its over-limit count').toBe(over.get(view.batchId) ?? 0);
        }

        // And with statuses ["Draft"] the answer lists only PB-3
        const drafts = await consoleOk<BatchView[]>(api, 'listPayoutBatches', { statuses: ['Draft'] });
        expect(
            drafts.map((view) => view.batchId),
            'Only the drafts, newest first'
        ).toEqual((await batchRows(api, "WHERE PW_Status__c = 'Draft'")).map((row) => row.Id));
        await expectRefused(
            await consoleCall(api, 'listPayoutBatches', { statuses: ['Lost'] }),
            400,
            'PW_Error_Validation'
        );
    });

    test(
        "A batch's payouts come 200 at a time, and the held ones on request @card:PRV-021",
        { tag: '@api' },
        async ({ orgApi: api }) => {
            // Tags: @card:PRV-021 @api @op:ProviderSlots.getPayoutBatch
            // Given a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // (the runner's admin; see the header)
            // And a Draft Payout Batch "PB-7" with 250 Payouts, 3 of them with Over Yearly Limit checked
            // The org's batch with the most payouts stands in for PB-7.
            const [pb7] = await query<BatchRow>(
                api,
                'SELECT Id, PW_Status__c, PW_Payout_Count__c, PW_Total_Amount__c FROM PW_Payout_Batch__c ' +
                    'ORDER BY PW_Payout_Count__c DESC, CreatedDate DESC LIMIT 1'
            );
            test.fixme(pb7 === undefined, NO_BATCHES);

            // When Casey calls ProviderSlots.getPayoutBatch for PB-7
            const first = await consoleOk<BatchDetail>(api, 'getPayoutBatch', { batchId: pb7.Id });

            // Then the answer has 200 payouts and a nextPayoutId, and canManage is true
            expect(first.canManage, 'The admin holds PW_Manage_Payouts').toBe(true);
            expect(first.batch.batchId, 'That batch').toBe(pb7.Id);
            expect(first.batch.payouts, 'Every payout counted').toBe(pb7.PW_Payout_Count__c);
            expect(first.payouts.length, 'At most a page').toBe(Math.min(PAGE_SIZE, pb7.PW_Payout_Count__c));
            expect(first.nextPayoutId !== null, 'A next page only when more remain').toBe(
                pb7.PW_Payout_Count__c > PAGE_SIZE
            );

            // And the call with that nextPayoutId as afterPayoutId answers the other 50 and no nextPayoutId
            const seen = first.payouts.map((line) => line.payoutId);
            let next = first.nextPayoutId;
            while (next !== null) {
                expect(next, 'The next page starts after the last payout').toBe(seen[seen.length - 1]);
                const page = await consoleOk<BatchDetail>(api, 'getPayoutBatch', {
                    batchId: pb7.Id,
                    afterPayoutId: next
                });
                seen.push(...page.payouts.map((line) => line.payoutId));
                next = page.nextPayoutId;
            }
            const records = await query<{ Id: string }>(
                api,
                `SELECT Id FROM PW_Payout__c WHERE PW_Payout_Batch__c = '${pb7.Id}' ORDER BY Id`
            );
            expect(seen, 'Every payout once, in Id order').toEqual(records.map((row) => row.Id));

            // And the call with filter "Over Limit" answers the 3 held payouts
            const held = await consoleOk<BatchDetail>(api, 'getPayoutBatch', { batchId: pb7.Id, filter: 'Over Limit' });
            const overRecords = await query<{ Id: string }>(
                api,
                `SELECT Id FROM PW_Payout__c WHERE PW_Payout_Batch__c = '${pb7.Id}' AND PW_Over_Year_Limit__c = true ORDER BY Id LIMIT ${PAGE_SIZE}`
            );
            expect(
                held.payouts.map((line) => line.payoutId),
                'Only the held ones'
            ).toEqual(overRecords.map((row) => row.Id));
            expect(
                held.payouts.every((line) => line.overYearLimit),
                'Each over the limit'
            ).toBe(true);
        }
    );

    test(
        'Someone who cannot read payout batches is refused @card:PRV-021',
        { tag: '@api' },
        async ({ orgApi: api }) => {
            // Tags: @card:PRV-021 @api @op:ProviderSlots.getPayoutBatch @negative @security
            // Given a staff user "Eve Events" with the "Portwood Event Staff" permission set group
            // The runner cannot sign in as Eve, so this checks that her group holds no Read on payout
            // batches, which is what the operations' gate checks; PW_ProviderSlotsBatchesServiceTest
            // signs in as her and gets the refusal.
            const eventStaffSets = await query<{ PermissionSetId: string }>(
                api,
                'SELECT PermissionSetId FROM PermissionSetGroupComponent ' +
                    "WHERE PermissionSetGroup.DeveloperName = 'PW_Event_Staff'"
            );
            expect(eventStaffSets.length, 'The Event Staff group is there').toBeGreaterThan(0);
            const readers = await query<{ ParentId: string }>(
                api,
                "SELECT ParentId FROM ObjectPermissions WHERE SobjectType = 'PW_Payout_Batch__c' AND PermissionsRead = true"
            );
            const readerSets = new Set(readers.map((grant) => grant.ParentId));
            expect(
                eventStaffSets.filter((component) => readerSets.has(component.PermissionSetId)),
                'Event Staff cannot read payout batches'
            ).toEqual([]);

            // And a Draft Payout Batch "PB-7"
            // When Eve calls ProviderSlots.listPayoutBatches and ProviderSlots.getPayoutBatch for PB-7
            // Then both answer "PW_Error_Not_Authorized" and nothing about PB-7 comes back
            // A batch that is not there answers the same as one the caller cannot read.
            const [person] = await query<{ Id: string }>(api, 'SELECT Id FROM Contact LIMIT 1');
            expect(person, 'The sample data has people').toBeDefined();
            await expectRefused(
                await consoleCall(api, 'getPayoutBatch', { batchId: person.Id }),
                404,
                'PW_Error_Not_Found'
            );
        }
    );
});
