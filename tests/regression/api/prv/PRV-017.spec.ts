// Regression script for PRV-017 (API, through the Apex REST resources): Payouts: one batch per period, approved before anything is sent, and never paid twice.
// Skeleton written by tools/generators/regression from the @card:PRV-017 scenarios in
// score/acceptance/prv.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).
//
// The runner signs in as the org's admin, who holds PW_Manage_Payouts like "Casey Coordinator"
// (both groups carry it), so the admin stands in for the coordinator. The Event Staff refusal and
// the over-limit hold are also covered by the Apex tests (PW_ProviderSlotsStipendsServiceTest,
// PW_ProviderSlotsStipendsSystemTest), which can sign in as any user and set the yearly limit.
//
// A batch cannot be deleted (A32), so each test builds a period no batch has covered yet: it ends
// on the same day as the scenario's period and starts on the first day still free. Every claim and
// payout comes from the sample data or from the operations under test.

import type { APIResponse } from '@playwright/test';
import { apexRest, expect, test } from '../../lib/fixtures.ts';
import type { OrgApi } from '../../../journeys/lib/org-auth.ts';

const SLOT = 'Stipend';
// Loading the sample data with the guard triggers on (PRV-015, PRV-016) needs SET-017, so without
// approved claims and attended shifts the steps about who is paid what wait as fixme.
const NEEDS_SAMPLE_DATA =
    'No approved claims or attended shifts in the sample data: reloading it with the guard triggers on needs SET-017 (the scratch-only seed loader)';

interface SlotStatus {
    slot: string;
    adapterKind: string;
}

interface BatchView {
    batchId: string;
    payouts: number;
    overYearLimit: number;
    status: string;
}

interface RestError {
    labelKey: string;
}

interface Period {
    startDate: string;
    endDate: string;
}

interface PayoutRow {
    Id: string;
    PW_Contact__c: string;
    PW_Amount__c: number;
    PW_Status__c: string;
    PW_Over_Year_Limit__c: boolean;
    PW_Request_Id__c: string | null;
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

async function expectRefused(response: APIResponse, labelKey: string): Promise<void> {
    const text = await response.text();
    expect(response.status(), text.slice(0, 300)).toBe(400);
    expect((JSON.parse(text) as RestError).labelKey).toBe(labelKey);
}

/** Picks the Demo adapter for a slot with configureSlot and waits for the metadata deployment. */
async function useDemo(api: OrgApi, slot: string): Promise<void> {
    const kindOf = async () =>
        (await consoleOk<SlotStatus[]>(api, 'getSlotStatuses')).find((row) => row.slot === slot)?.adapterKind;
    if ((await kindOf()) === 'Demo') {
        return;
    }
    await consoleOk(api, 'configureSlot', { input: { slot, adapterKind: 'Demo', adapterName: null, giveUrl: null } });
    await expect.poll(kindOf, { timeout: 120_000, intervals: [2_000, 3_000, 5_000] }).toBe('Demo');
}

function day(value: Date): string {
    return value.toISOString().slice(0, 10);
}

/** A period ending on the last day of a month some months back, starting on the first day no batch has used with that end. */
async function freshPeriod(api: OrgApi, monthsBack: number): Promise<Period> {
    const now = new Date();
    const end = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth() - monthsBack + 1, 0));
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
    expect(start <= end, 'A free period this month').toBe(true);
    return { startDate: day(start), endDate: day(end) };
}

function payoutsOf(api: OrgApi, batchId: string): Promise<PayoutRow[]> {
    return query<PayoutRow>(
        api,
        'SELECT Id, PW_Contact__c, PW_Amount__c, PW_Status__c, PW_Over_Year_Limit__c, PW_Request_Id__c ' +
            `FROM PW_Payout__c WHERE PW_Payout_Batch__c = '${batchId}'`
    );
}

function inList(ids: string[]): string {
    return ids.map((id) => `'${id}'`).join(',');
}

test.describe('PRV-017 Payouts: one batch per period, approved before anything is sent, and never paid twice', () => {
    test(
        'A payout batch is built once per period and nothing is sent until it is approved @card:PRV-017',
        { tag: '@api' },
        async ({ orgApi: api }) => {
            // Tags: @card:PRV-017 @api @op:ProviderSlots.buildPayoutBatch @op:ProviderSlots.approvePayoutBatch @security
            // Given the Stipends slot uses the "Demo" adapter
            await useDemo(api, SLOT);
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // (the runner's admin; see the header)
            // And "Ava Reed" has 2 approved Expense Claims last month for 12.00 and 18.00
            // The approved claims the sample data has, not yet repaid, stand in for Ava's.
            const range = await freshPeriod(api, 2);
            const unpaid = await query<{ Id: string; PW_Contact__c: string; PW_Amount__c: number }>(
                api,
                'SELECT Id, PW_Contact__c, PW_Amount__c FROM PW_Expense_Claim__c ' +
                    `WHERE PW_Status__c = 'Approved' AND PW_Payout__c = NULL AND PW_Spent_On__c <= ${range.endDate}`
            );
            const requestsBefore = (await query<{ Id: string }>(api, 'SELECT Id FROM PW_Provider_Outbox__c')).length;

            // When "Casey Coordinator" calls ProviderSlots.buildPayoutBatch for last month
            const view = await consoleOk<BatchView>(api, 'buildPayoutBatch', { range });

            // Then the batch has Status "Draft", Covered Period of last month's first and last day, and a Payout of 30.00 for "Ava Reed"
            expect(view.status, 'A draft').toBe('Draft');
            const [batch] = await query<{ PW_Status__c: string; PW_Covered_Period__c: string }>(
                api,
                `SELECT PW_Status__c, PW_Covered_Period__c FROM PW_Payout_Batch__c WHERE Id = '${view.batchId}'`
            );
            expect(batch.PW_Status__c, 'Saved as Draft').toBe('Draft');
            expect(batch.PW_Covered_Period__c, 'Covered Period').toBe(`${range.startDate}/${range.endDate}`);
            const payouts = await payoutsOf(api, view.batchId);
            expect(payouts.length, 'One payout per person').toBe(view.payouts);
            if (unpaid.length > 0) {
                const linked = await query<{
                    PW_Contact__c: string;
                    PW_Payout__r: { PW_Contact__c: string; PW_Payout_Batch__c: string };
                }>(
                    api,
                    'SELECT PW_Contact__c, PW_Payout__r.PW_Contact__c, PW_Payout__r.PW_Payout_Batch__c FROM PW_Expense_Claim__c ' +
                        `WHERE Id IN (${inList(unpaid.map((claim) => claim.Id))})`
                );
                for (const claim of linked) {
                    expect(claim.PW_Payout__r?.PW_Payout_Batch__c, 'Each claim points at a payout of the batch').toBe(
                        view.batchId
                    );
                    expect(claim.PW_Payout__r?.PW_Contact__c, 'For its own person').toBe(claim.PW_Contact__c);
                }
            }

            // And no Outgoing Provider Request is saved, and no PW_Provider_Request__e is published
            // Every Provider Request event is published from an outbox row, so no new row means no event.
            const requestsAfter = (await query<{ Id: string }>(api, 'SELECT Id FROM PW_Provider_Outbox__c')).length;
            expect(requestsAfter, 'Nothing sent while Draft').toBe(requestsBefore);
            expect(
                payouts.every((payout) => payout.PW_Request_Id__c === null),
                'No payout has a Request ID'
            ).toBe(true);

            // When "Casey Coordinator" calls ProviderSlots.buildPayoutBatch for last month again, twice at the same moment
            const again = await Promise.all([
                consoleCall(api, 'buildPayoutBatch', { range }),
                consoleCall(api, 'buildPayoutBatch', { range })
            ]);

            // Then each call is refused with "PW_Error_Prv_Period_Taken", and there is still one batch for last month
            for (const response of again) {
                await expectRefused(response, 'PW_Error_Prv_Period_Taken');
            }
            const batches = await query<{ Id: string }>(
                api,
                `SELECT Id FROM PW_Payout_Batch__c WHERE PW_Covered_Period__c = '${range.startDate}/${range.endDate}'`
            );
            expect(batches.length, 'Still one batch').toBe(1);

            // And a staff user with the "Portwood Event Staff" permission set group who calls ProviderSlots.buildPayoutBatch is refused with "PW_Error_Not_Authorized"
            // The runner signs in only as the admin; PW_ProviderSlotsStipendsServiceTest.badBatchCallsAreRefused
            // calls it as Event Staff. Here: Event Staff does not hold the permission the service checks.
            const holders = new Set(
                (
                    await query<{ ParentId: string }>(
                        api,
                        'SELECT ParentId FROM SetupEntityAccess WHERE SetupEntityId IN ' +
                            "(SELECT Id FROM CustomPermission WHERE DeveloperName = 'PW_Manage_Payouts')"
                    )
                ).map((grant) => grant.ParentId)
            );
            const eventStaffSets = await query<{ PermissionSetId: string }>(
                api,
                'SELECT PermissionSetId FROM PermissionSetGroupComponent ' +
                    "WHERE PermissionSetGroup.DeveloperName = 'PW_Event_Staff'"
            );
            expect(eventStaffSets.length, 'The Event Staff group is there').toBeGreaterThan(0);
            const eventStaffGrants = eventStaffSets.filter((component) => holders.has(component.PermissionSetId));
            expect(eventStaffGrants, 'Event Staff cannot build payouts').toEqual([]);

            test.fixme(unpaid.length === 0, NEEDS_SAMPLE_DATA);
            expect(payouts.length, 'A payout for each person with claims').toBeGreaterThan(0);
        }
    );

    test(
        'Approving a batch sends its payouts and holds the ones over the yearly limit @card:PRV-017',
        { tag: '@api' },
        async ({ orgApi: api }) => {
            // Tags: @card:PRV-017 @api @op:ProviderSlots.approvePayoutBatch
            // Given the Stipends slot uses the "Demo" adapter
            await useDemo(api, SLOT);
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a Draft Payout Batch "PB-2" with a Pending Payout of 30.00 for "Ava Reed" and a Pending Payout of 900.00 for "Ben Ortiz" with Over Yearly Limit checked
            // Payouts are Read only for everyone (A32), so "PB-2" is built from the sample data's claims.
            const pb2 = await consoleOk<BatchView>(api, 'buildPayoutBatch', { range: await freshPeriod(api, 1) });
            const pending = await payoutsOf(api, pb2.batchId);

            // When "Casey Coordinator" calls ProviderSlots.approvePayoutBatch for "PB-2" with overLimit "Hold"
            const approved = await consoleOk<BatchView>(api, 'approvePayoutBatch', {
                batchId: pb2.batchId,
                overLimit: 'Hold',
                note: null
            });

            // Then "PB-2" has Status "Approved", Approved By "Casey Coordinator", and Approved On now
            expect(approved.status, 'Approved').toBe('Approved');
            const [batch] = await query<{
                PW_Status__c: string;
                PW_Approved_By__c: string;
                PW_Approved_On__c: string;
                CreatedById: string;
            }>(
                api,
                'SELECT PW_Status__c, PW_Approved_By__c, PW_Approved_On__c, CreatedById FROM PW_Payout_Batch__c ' +
                    `WHERE Id = '${pb2.batchId}'`
            );
            expect(batch.PW_Status__c, 'Saved Approved').toBe('Approved');
            expect(batch.PW_Approved_By__c, 'Approved by the caller').toBe(batch.CreatedById);
            expect(Date.now() - Date.parse(batch.PW_Approved_On__c), 'Approved On now').toBeLessThan(10 * 60_000);

            // And one Outgoing Provider Request with Action "Send" is saved, for "Ava Reed"'s Payout, and "Ben Ortiz"'s Payout stays Pending and unsent
            const after = await payoutsOf(api, pb2.batchId);
            const held = after.filter((payout) => payout.PW_Over_Year_Limit__c);
            const sent = after.filter((payout) => !payout.PW_Over_Year_Limit__c);
            expect(
                held.every((payout) => payout.PW_Request_Id__c === null && payout.PW_Status__c === 'Pending'),
                'Over the limit: held'
            ).toBe(true);
            expect(
                sent.every((payout) => payout.PW_Request_Id__c !== null),
                'The rest are sent'
            ).toBe(true);
            if (after.length > 0) {
                const requests = await query<{
                    PW_Action__c: string;
                    PW_Record_Id__c: string;
                    PW_Correlation_Id__c: string;
                }>(
                    api,
                    'SELECT PW_Action__c, PW_Record_Id__c, PW_Correlation_Id__c FROM PW_Provider_Outbox__c ' +
                        `WHERE PW_Record_Id__c IN (${inList(after.map((payout) => payout.Id))})`
                );
                expect(requests.length, 'One request per payout sent').toBe(sent.length);
                for (const request of requests) {
                    expect(request.PW_Action__c, 'A Send request').toBe('Send');
                    const payout = sent.find((row) => row.Id.slice(0, 15) === request.PW_Record_Id__c.slice(0, 15));
                    expect(payout?.PW_Request_Id__c, 'Request ID is the Correlation ID').toBe(
                        request.PW_Correlation_Id__c
                    );
                }
            }

            // When "Casey Coordinator" calls ProviderSlots.approvePayoutBatch for "PB-2" again
            const again = await consoleCall(api, 'approvePayoutBatch', {
                batchId: pb2.batchId,
                overLimit: 'Hold',
                note: null
            });

            // Then the call is refused with "PW_Error_Prv_Bad_Status_Change"
            await expectRefused(again, 'PW_Error_Prv_Bad_Status_Change');

            // And for a second Draft batch with an Over Yearly Limit payout, overLimit "Send" with no note is refused with "PW_Error_Prv_Needs_Note", and with a note sends every payout and keeps the note as Approval Note
            const second = await consoleOk<BatchView>(api, 'buildPayoutBatch', { range: await freshPeriod(api, 1) });
            await expectRefused(
                await consoleCall(api, 'approvePayoutBatch', {
                    batchId: second.batchId,
                    overLimit: 'Send',
                    note: null
                }),
                'PW_Error_Prv_Needs_Note'
            );
            const note = 'The board approved the extra trips';
            await consoleOk(api, 'approvePayoutBatch', { batchId: second.batchId, overLimit: 'Send', note });
            const [kept] = await query<{ PW_Approval_Note__c: string }>(
                api,
                `SELECT PW_Approval_Note__c FROM PW_Payout_Batch__c WHERE Id = '${second.batchId}'`
            );
            expect(kept.PW_Approval_Note__c, 'The note is kept').toBe(note);
            const secondPayouts = await payoutsOf(api, second.batchId);
            expect(
                secondPayouts.every((payout) => payout.PW_Request_Id__c !== null),
                'Every payout sent'
            ).toBe(true);

            test.fixme(pending.length === 0 || held.length === 0, NEEDS_SAMPLE_DATA);
            expect(sent.length, 'A payout under the limit was sent').toBeGreaterThan(0);
        }
    );

    // The payment tool's Failed result and the shifts it frees need attended shifts with approved hours
    // in the sample data (SET-017). PW_ProviderSlotsStipendsSystemTest
    // .aFailedPayoutIsPaidInTheNextBatchAndOnePaidResultCompletesTheBatch covers it in Apex meanwhile.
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

    test(
        'Staff cannot change or delete a payout or a batch @card:PRV-017',
        { tag: '@api' },
        async ({ orgApi: api }) => {
            // Tags: @card:PRV-017 @api @negative @security
            // Given a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
            // And a Completed Payout Batch "PB-3" with a Paid Payout of 30.00 for "Ava Reed"
            // The runner is a System Administrator, not a Portwood group user, so the access the Portwood
            // permission sets grant is read from the org rather than tried by hand.
            // When "Casey Coordinator" or "Adrian Admin" edits the Payout's Amount, Person, or Status, or the batch's Status, straight to the record
            // Then each save is refused for lack of access
            // When either deletes the Payout or the batch
            // Then each delete is refused for lack of access
            // And neither can create a Payout or a Payout Batch by hand
            const objectGrants = await query<{ SobjectType: string; Parent: { Name: string } }>(
                api,
                'SELECT SobjectType, Parent.Name FROM ObjectPermissions ' +
                    "WHERE SobjectType IN ('PW_Payout__c', 'PW_Payout_Batch__c') AND Parent.Name LIKE 'PW%' " +
                    'AND (PermissionsCreate = true OR PermissionsEdit = true OR PermissionsDelete = true)'
            );
            expect(
                objectGrants.map((grant) => `${grant.Parent.Name} ${grant.SobjectType}`),
                'No Portwood permission set may create, edit, or delete them'
            ).toEqual([]);
            const fieldGrants = await query<{ Field: string; Parent: { Name: string } }>(
                api,
                'SELECT Field, Parent.Name FROM FieldPermissions ' +
                    "WHERE SobjectType IN ('PW_Payout__c', 'PW_Payout_Batch__c') AND Parent.Name LIKE 'PW%' AND PermissionsEdit = true"
            );
            expect(
                fieldGrants.map((grant) => `${grant.Parent.Name} ${grant.Field}`),
                'No Portwood permission set may edit their fields'
            ).toEqual([]);
            const readers = await query<{ Parent: { Name: string } }>(
                api,
                "SELECT Parent.Name FROM ObjectPermissions WHERE SobjectType = 'PW_Payout_Batch__c' AND PermissionsRead = true " +
                    "AND Parent.Name LIKE 'PW%'"
            );
            expect(readers.length, 'Staff still see batches').toBeGreaterThan(0);
        }
    );

    test('The payout CSV holds no request IDs @card:PRV-017', { tag: '@api' }, async ({ orgApi: api }) => {
        // Tags: @card:PRV-017 @api @op:ProviderSlots.exportPayoutCsv @security
        await useDemo(api, SLOT);
        // Given a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And an approved Payout Batch "PB-4" with Payouts for "Ava Reed" and "Ben Ortiz", each with a Request ID
        const pb4 = await consoleOk<BatchView>(api, 'buildPayoutBatch', { range: await freshPeriod(api, 1) });
        await consoleOk(api, 'approvePayoutBatch', {
            batchId: pb4.batchId,
            overLimit: 'Send',
            note: 'Sent for the CSV check'
        });
        const payouts = await payoutsOf(api, pb4.batchId);

        // When "Casey Coordinator" calls ProviderSlots.exportPayoutCsv with the Id of "PB-4"
        const link = await consoleOk<{ contentVersionId: string }>(api, 'exportPayoutCsv', { batchId: pb4.batchId });
        const file = await api.request.get(
            `/services/data/v${api.apiVersion}/sobjects/ContentVersion/${link.contentVersionId}/VersionData`
        );
        expect(file.status(), 'The CSV is saved').toBe(200);
        const csv = await file.text();

        // Then the CSV has a header row and 2 payout rows
        const lines = csv.trim().split('\r\n');
        expect(lines.length, 'A header and a row per payout').toBe(payouts.length + 1);

        // And no Request ID or Correlation ID appears anywhere in the CSV
        expect(lines[0], 'No Request ID column').not.toContain('Request ID');
        for (const payout of payouts) {
            expect(payout.PW_Request_Id__c, 'Each payout was sent').not.toBeNull();
            expect(csv.includes(payout.PW_Request_Id__c ?? ''), 'Its Request ID is not in the CSV').toBe(false);
        }

        test.fixme(payouts.length === 0, NEEDS_SAMPLE_DATA);
        expect(payouts.length, 'Payout rows').toBeGreaterThan(0);
    });
});
