// Regression script for PRV-014 (API, through the Apex REST resources): Provider slots service: test requests for admins only, and checkouts and payment results checked.
// Skeleton written by tools/generators/regression from the @card:PRV-014 scenarios in
// score/acceptance/prv.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import type { APIResponse } from '@playwright/test';
import { apexRest, expect, test } from '../../lib/fixtures.ts';
import { aloneWithTheSlots } from './prvSupport.ts';
import type { OrgApi } from '../../../journeys/lib/org-auth.ts';

// The change event reaches the trigger about 16 seconds after the save; allow for a slow org.
const SEND_WAIT_MS = 120_000;
const WRONG_AMOUNT = 'PW_Error_Prv_Wrong_Amount';

interface SlotStatus {
    slot: string;
    adapterKind: string;
    ready: boolean;
    lastTestAt: string | null;
}

interface OutboxRow {
    Id: string;
    PW_Slot__c: string;
    PW_Action__c: string;
    PW_Adapter_Name__c: string;
    PW_Record_Id__c: string | null;
    PW_Correlation_Id__c: string;
    PW_Sent_On__c: string | null;
    LastModifiedBy: { UserType: string } | null;
}

interface RegistrationRow {
    Id: string;
    PW_Amount_Due__c: number;
}

interface PaymentRow {
    Id: string;
    PW_Amount__c: number;
    PW_Status__c: string;
    PW_Request_Id__c: string;
    PW_Paid_Amount__c: number | null;
    PW_Refunded_Amount__c: number | null;
}

interface PaymentAnswer {
    recordId: string | null;
    success: boolean;
    errorKey: string | null;
}

const OUTBOX_FIELDS =
    'Id, PW_Slot__c, PW_Action__c, PW_Adapter_Name__c, PW_Record_Id__c, PW_Correlation_Id__c, PW_Sent_On__c, LastModifiedBy.UserType';

function soqlTime(time: number): string {
    return new Date(time).toISOString().replace(/\.\d{3}Z$/, 'Z');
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
async function useDemo(api: OrgApi, slot: string): Promise<void> {
    const kindOf = async () =>
        (await consoleOk<SlotStatus[]>(api, 'getSlotStatuses')).find((row) => row.slot === slot)?.adapterKind;
    if ((await kindOf()) === 'Demo') {
        return;
    }
    await consoleOk(api, 'configureSlot', { input: { slot, adapterKind: 'Demo', adapterName: null, giveUrl: null } });
    await expect.poll(kindOf, { timeout: 120_000, intervals: [2_000, 3_000, 5_000] }).toBe('Demo');
}

/** Runs Apex as the runner's admin through the Tooling API, as the system caller of an internal operation. */
async function runApex(api: OrgApi, body: string): Promise<void> {
    const response = await api.request.get(`/services/data/v${api.apiVersion}/tooling/executeAnonymous`, {
        params: { anonymousBody: body }
    });
    expect(response.status(), 'The Apex runs').toBe(200);
    const result = (await response.json()) as { success: boolean; compileProblem?: string; exceptionMessage?: string };
    expect(result.compileProblem ?? result.exceptionMessage ?? '', 'No Apex error').toBe('');
    expect(result.success).toBe(true);
}

/** Calls ProviderSlots.requestCheckout, an internal operation the portal booking calls, as the system. */
function requestCheckout(api: OrgApi, registrationIds: string[]): Promise<void> {
    const ids = registrationIds.map((id) => `'${id}'`).join(', ');
    return runApex(api, `PW_ProviderSlotsServices.payments().requestCheckout(new List<Id>{ ${ids} });`);
}

/** Pending registrations with an amount due and no Payment yet, from the sample data. */
async function unpaidRegistrations(api: OrgApi, needed: number): Promise<RegistrationRow[]> {
    const rows = await query<RegistrationRow>(
        api,
        "SELECT Id, PW_Amount_Due__c FROM PW_Registration__c WHERE PW_Payment_Status__c = 'Pending' " +
            'AND PW_Amount_Due__c > 0 AND Id NOT IN (SELECT PW_Registration__c FROM PW_Payment__c) ' +
            `ORDER BY CreatedDate DESC LIMIT ${needed}`
    );
    expect(rows.length, 'The sample data has Pending registrations with an amount due').toBe(needed);
    return rows;
}

async function paymentsFor(api: OrgApi, registrationId: string): Promise<PaymentRow[]> {
    return query<PaymentRow>(
        api,
        'SELECT Id, PW_Amount__c, PW_Status__c, PW_Request_Id__c, PW_Paid_Amount__c, PW_Refunded_Amount__c ' +
            `FROM PW_Payment__c WHERE PW_Registration__c = '${registrationId}'`
    );
}

/** Waits until a saved request is sent, and checks the change-event trigger sent it, not the caller. */
async function expectSentByTheTrigger(api: OrgApi, requestId: string): Promise<void> {
    let row: OutboxRow | undefined;
    await expect
        .poll(
            async () => {
                row = (
                    await query<OutboxRow>(
                        api,
                        `SELECT ${OUTBOX_FIELDS} FROM PW_Provider_Outbox__c WHERE Id = '${requestId}'`
                    )
                )[0];
                return row?.PW_Sent_On__c ?? null;
            },
            { timeout: SEND_WAIT_MS, intervals: [5_000] }
        )
        .not.toBeNull();
    expect(row?.LastModifiedBy?.UserType, 'Sent by the Automated Process user, not by the call').toBe(
        'AutomatedProcess'
    );
}

async function recordPayment(api: OrgApi, requestKey: string, status: string, amount?: number): Promise<PaymentAnswer> {
    const response = await api.request.post(
        `/services/data/v${api.apiVersion}/actions/custom/apex/PW_RecordPaymentAction`,
        {
            data: { inputs: [{ requestKey, status, ...(amount === undefined ? {} : { amount }) }] }
        }
    );
    const text = await response.text();
    expect(response.status(), `Record Payment answered: ${text.slice(0, 400)}`).toBe(200);
    const [answer] = JSON.parse(text) as Array<{ isSuccess: boolean; outputValues: PaymentAnswer }>;
    expect(answer.isSuccess).toBe(true);
    return answer.outputValues;
}

test.describe('PRV-014 Provider slots service: test requests for admins only, and checkouts and payment results checked', () => {
    test(
        'Only admins send a test request, and it goes out through the outbox @card:PRV-014',
        { tag: '@api' },
        async ({ orgApi }) => {
            // Tags: @card:PRV-014 @api @op:ProviderSlots.sendTestRequest @negative @security
            // Given the Background Checks slot uses the "Demo" adapter
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
            // And a staff user "Erin Events" with the "Portwood Event Staff" permission set group
            // When "Erin Events" calls ProviderSlots.sendTestRequest with slot "Background Check"
            // Then the call is refused with "PW_Error_Not_Authorized"
            // And no Outgoing Provider Request is saved
            // When "Adrian Admin" calls ProviderSlots.sendTestRequest with slot "Background Check"
            // Then one Outgoing Provider Request (PW_Provider_Outbox__c) is saved with Slot "Background Check", Adapter Name "Demo", and Action "Test"
            // And the call itself publishes no PW_Provider_Request__e
            // The persona logins come with PRV-010's catch-up; here the grant that refuses Erin is checked:
            // only the Portwood Admin group holds PW_Manage_Setup, which sendTestRequest checks first.
            const holders = await query<{ Parent: { PermissionSetGroup: { DeveloperName: string } | null } }>(
                orgApi,
                'SELECT Parent.PermissionSetGroup.DeveloperName FROM SetupEntityAccess WHERE SetupEntityId IN ' +
                    "(SELECT Id FROM CustomPermission WHERE DeveloperName = 'PW_Manage_Setup') AND Parent.PermissionSetGroupId != null"
            );
            const groups = [...new Set(holders.map((row) => row.Parent.PermissionSetGroup?.DeveloperName))];
            expect(
                groups.filter((name) => name?.startsWith('PW_')),
                'Only Portwood Admin holds PW_Manage_Setup'
            ).toEqual(['PW_Admin']);

            await aloneWithTheSlots(async () => {
                await useDemo(orgApi, 'Background Check');
                const sentFrom = soqlTime(Date.now() - 1000);
                const status = await consoleOk<SlotStatus>(orgApi, 'sendTestRequest', { slot: 'Background Check' });
                expect(status.ready).toBe(true);
                expect(status.lastTestAt).not.toBeNull();
                const saved = await query<OutboxRow>(
                    orgApi,
                    `SELECT ${OUTBOX_FIELDS} FROM PW_Provider_Outbox__c WHERE PW_Action__c = 'Test' AND CreatedDate >= ${sentFrom}`
                );
                expect(saved, 'One Outgoing Provider Request').toHaveLength(1);
                expect(saved[0].PW_Slot__c).toBe('Background Check');
                expect(saved[0].PW_Adapter_Name__c).toBe('Demo');
                expect(saved[0].PW_Record_Id__c).toBeNull();
                await expectSentByTheTrigger(orgApi, saved[0].Id);
            });
        }
    );

    test(
        'A checkout request is saved, never published, and priced from the registration @card:PRV-014',
        { tag: '@api' },
        async ({ orgApi }) => {
            // Tags: @card:PRV-014 @api @op:ProviderSlots.requestCheckout @system @security
            // Given the Payments slot uses the "Demo" adapter
            // And "Ava Reed" has a Registration "R-1" with Amount Due 40.00 and Payment Status "Pending"
            // And "Ava Reed" has a Registration "R-2" with Payment Status "Pending" and an open Pending Payment
            // And "Ava Reed" has a Registration "R-3" with Payment Status "Paid"
            // When the system calls ProviderSlots.requestCheckout with "R-1", "R-2", and "R-3"
            // Then one Payment is saved, for "R-1", with Amount 40.00, and one Outgoing Provider Request with Action "Checkout" for it
            // And "R-2" and "R-3" get no new Payment and no request
            // And the call publishes no PW_Provider_Request__e
            // The Payments slot stays on its shipped adapter here: the Demo adapter would answer the request and
            // change the Payment while the checks below run. A paid registration comes from the sample data.
            // "R-2" is "R-1" asked again: its first checkout left it an open Pending Payment.
            const [r1] = await unpaidRegistrations(orgApi, 1);
            const paid = await query<{ Id: string }>(
                orgApi,
                "SELECT Id FROM PW_Registration__c WHERE PW_Payment_Status__c = 'Paid' LIMIT 1"
            );
            expect(paid, 'The sample data has a paid registration').toHaveLength(1);
            const savedFrom = soqlTime(Date.now() - 1000);
            await requestCheckout(orgApi, [r1.Id, paid[0].Id]);
            const payments = await paymentsFor(orgApi, r1.Id);
            expect(payments, 'One Payment for the Pending registration').toHaveLength(1);
            expect(payments[0].PW_Amount__c, 'Priced from Amount Due').toBe(r1.PW_Amount_Due__c);
            expect(payments[0].PW_Status__c).toBe('Pending');
            expect(await paymentsFor(orgApi, paid[0].Id), 'A paid registration gets none').toEqual([]);

            await requestCheckout(orgApi, [r1.Id]);
            expect(await paymentsFor(orgApi, r1.Id), 'An open Payment gets no second one').toEqual(payments);

            const requests = await query<OutboxRow>(
                orgApi,
                `SELECT ${OUTBOX_FIELDS} FROM PW_Provider_Outbox__c WHERE PW_Action__c = 'Checkout' AND CreatedDate >= ${savedFrom}`
            );
            expect(requests, 'One Checkout request, for the new Payment only').toHaveLength(1);
            const forR1 = requests.filter((row) => row.PW_Record_Id__c === payments[0].Id);
            expect(forR1, 'About the new Payment').toHaveLength(1);
            expect(forR1[0].PW_Slot__c).toBe('Payment');
            expect(forR1[0].PW_Correlation_Id__c, 'Carrying its Request ID').toBe(payments[0].PW_Request_Id__c);
            await expectSentByTheTrigger(orgApi, forR1[0].Id);
        }
    );

    test('A payment result must match the amount due @card:PRV-014', { tag: '@api' }, async ({ orgApi }) => {
        // Tags: @card:PRV-014 @api @op:ProviderSlots.recordPaymentResults @system @negative @security
        // Given "Ava Reed" has a Payment "P-1" with Amount 40.00, Status "Pending", and request key "{request key 4}"
        // And a user who holds PW_Provider_Intake runs the Record Payment action
        // And these cases, each tried on its own:
        //   | result                                                    |
        //   | Paid with amount 0.01                                     |
        //   | Paid with amount -5.00                                    |
        //   | Paid with amount 400.00                                   |
        // When the action records the case's result for "{request key 4}"
        // Then that result fails with "PW_Error_Prv_Wrong_Amount"
        // And "P-1" keeps Amount 40.00 and Status "Pending", and the Registration is not confirmed
        // When the action records Paid with amount 40.00, then Refunded with amount 30.00, then Refunded with amount 20.00
        // Then "P-1" has Amount Received 40.00 and Refunded Amount 30.00, Amount stays 40.00, and the last result fails with "PW_Error_Prv_Wrong_Amount"
        // The runner's admin holds PW_Provider_Intake. "P-1" comes from a checkout of a sample registration,
        // so its amount is that registration's Amount Due rather than 40.00.
        const [registration] = await unpaidRegistrations(orgApi, 1);
        await requestCheckout(orgApi, [registration.Id]);
        const [p1] = await paymentsFor(orgApi, registration.Id);
        const amount = p1.PW_Amount__c;
        for (const wrong of [0.01, -5, amount * 10]) {
            const answer = await recordPayment(orgApi, p1.PW_Request_Id__c, 'Paid', wrong);
            expect(answer.success, `Paid ${wrong}`).toBe(false);
            expect(answer.errorKey, `Paid ${wrong}`).toBe(WRONG_AMOUNT);
        }
        const [untouched] = await paymentsFor(orgApi, registration.Id);
        expect(untouched.PW_Amount__c).toBe(amount);
        expect(untouched.PW_Status__c).toBe('Pending');
        const [stillPending] = await query<{ PW_Payment_Status__c: string }>(
            orgApi,
            `SELECT PW_Payment_Status__c FROM PW_Registration__c WHERE Id = '${registration.Id}'`
        );
        expect(stillPending.PW_Payment_Status__c, 'The registration is not confirmed').toBe('Pending');

        expect((await recordPayment(orgApi, p1.PW_Request_Id__c, 'Paid', amount)).success, 'Paid in full').toBe(true);
        const firstRefund = Math.round(amount * 75) / 100;
        const secondRefund = Math.round(amount * 50) / 100;
        expect((await recordPayment(orgApi, p1.PW_Request_Id__c, 'Refunded', firstRefund)).success).toBe(true);
        const last = await recordPayment(orgApi, p1.PW_Request_Id__c, 'Refunded', secondRefund);
        expect(last.success).toBe(false);
        expect(last.errorKey).toBe(WRONG_AMOUNT);
        const [after] = await paymentsFor(orgApi, registration.Id);
        expect(after.PW_Paid_Amount__c, 'Amount Received').toBe(amount);
        expect(after.PW_Refunded_Amount__c, 'Refunded Amount').toBe(firstRefund);
        expect(after.PW_Amount__c, 'Amount never changes').toBe(amount);
    });
});
