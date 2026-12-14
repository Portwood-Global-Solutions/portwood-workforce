// Regression script for PRV-004 (API, through the Apex REST resources): Provider slots service: stipends.
// Skeleton written by tools/generators/regression from the @card:PRV-004 scenarios in
// score/acceptance/prv.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { apexRest, expect, test } from '../../lib/fixtures.ts';
import { portalSession } from '../../lib/portalSession.ts';
import {
    RUN,
    consoleCall,
    consoleOk,
    claimant,
    count,
    day,
    expectNotAuthorized,
    expectRefused,
    invoke,
    missingId,
    myUserId,
    query,
    RECEIPT_JPEG,
    setStipends,
    tryInvoke,
    useAdapter,
    waitForMessage,
    type RecordResult
} from './prvSupport.ts';

// Filled in by PRV-010. The scripts run as the org's admin (the runner's CLI user), who holds the
// Coordinator's rights, so "Casey Coordinator" below is that admin. Expense Claims come only from the
// portal (submitMyExpenseClaim), so the staff scenarios use the claims the sample data loads, and the
// payout scenarios build their own batch from them. A test.fixme left here names the helper it waits for.

interface ClaimView {
    claimId: string;
    contactName: string | null;
    status: string;
}

interface ClaimRow {
    Id: string;
    PW_Contact__c: string;
    PW_Status__c: string;
    PW_Spent_On__c: string;
    PW_Approved_By__c: string | null;
    PW_Payout__c: string | null;
}

interface BatchView {
    batchId: string;
    payouts: number;
    total: number;
    overYearLimit: number;
    status: string;
}

interface PayoutRow {
    Id: string;
    PW_Contact__c: string;
    PW_Amount__c: number;
    PW_Status__c: string;
    PW_Request_Id__c: string;
    PW_Provider_Ref__c: string | null;
}

const CLAIM_FIELDS = 'Id, PW_Contact__c, PW_Status__c, PW_Spent_On__c, PW_Approved_By__c, PW_Payout__c';

function claims(api: Parameters<typeof query>[0], where: string): Promise<ClaimRow[]> {
    return query<ClaimRow>(api, `SELECT ${CLAIM_FIELDS} FROM PW_Expense_Claim__c WHERE ${where} ORDER BY Id`);
}

function payouts(api: Parameters<typeof query>[0], batchId: string): Promise<PayoutRow[]> {
    return query<PayoutRow>(
        api,
        `SELECT Id, PW_Contact__c, PW_Amount__c, PW_Status__c, PW_Request_Id__c, PW_Provider_Ref__c FROM PW_Payout__c WHERE PW_Payout_Batch__c = '${batchId}' ORDER BY Id`
    );
}

/**
 * The rate of the Per Mile rule Portwood prices a claim with no assignment by, on a day: the rules in
 * effect, newest first, and among them one for every program before one for a program.
 */
async function mileageRateFor(api: Parameters<typeof query>[0], onDay: string): Promise<number> {
    const rules = await query<{ PW_Rate__c: number; PW_Program__c: string | null; PW_Role__c: string | null }>(
        api,
        `SELECT PW_Rate__c, PW_Program__c, PW_Role__c FROM PW_Stipend_Rule__c WHERE PW_Active__c = true AND PW_Rate_Type__c = 'Per Mile' AND PW_Rate__c != null AND (PW_Effective_From__c = null OR PW_Effective_From__c <= ${onDay}) AND (PW_Effective_To__c = null OR PW_Effective_To__c >= ${onDay}) ORDER BY PW_Effective_From__c DESC NULLS LAST, CreatedDate DESC`
    );
    expect(rules.length, 'the sample data has a Per Mile rule in effect').toBeGreaterThan(0);
    const fit = (rule: { PW_Program__c: string | null; PW_Role__c: string | null }) =>
        2 * (rule.PW_Role__c ? -4 : 0) + (rule.PW_Program__c ? -4 : 0);
    return rules.reduce((best, rule) => (fit(rule) > fit(best) ? rule : best)).PW_Rate__c;
}

function cents(amount: number): number {
    return Math.round(amount * 100);
}

/** The batch the payout scenarios build and then export and pay, in file order. */
let built: BatchView | undefined;

/**
 * Approves the built batch once (PRV-017: a batch is sent only when someone approves it) and waits
 * until the outbox has sent every payout, so each one is Sent with its request key.
 */
async function approveBuilt(api: Parameters<typeof query>[0]): Promise<PayoutRow[]> {
    expect(built, 'the batch built above').toBeTruthy();
    const batchId = (built as BatchView).batchId;
    const [batch] = await query<{ PW_Status__c: string }>(
        api,
        `SELECT PW_Status__c FROM PW_Payout_Batch__c WHERE Id = '${batchId}'`
    );
    if (batch.PW_Status__c === 'Draft') {
        await consoleOk(api, 'approvePayoutBatch', {
            batchId,
            overLimit: 'Send',
            note: 'Approved by the regression script'
        });
    }
    await expect
        .poll(
            async () =>
                (await payouts(api, batchId)).every((row) => row.PW_Request_Id__c && row.PW_Status__c !== 'Pending'),
            { timeout: 120_000, intervals: [2_000, 3_000, 5_000] }
        )
        .toBe(true);
    return payouts(api, batchId);
}

test.describe('PRV-004 Provider slots service: stipends', () => {
    test.describe.configure({ mode: 'serial' });

    test(
        'The signed-in volunteer claims mileage or an expense with a receipt photo @card:PRV-004',
        { tag: '@api' },
        async ({ orgApi, guest }) => {
            // Tags: @card:PRV-004 @api @op:ProviderSlots.submitMyExpenseClaim @guest
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // And Portwood Settings Stipends On is checked
            // And a Stipend Rule "Driver mileage" with Paid By "Per Mile" and Rate 0.50
            // And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
            // When "Ava Reed" posts to portwood/v1/provider-slots/submitMyExpenseClaim with:
            //   """json
            //   { "claim": { "kind": "Mileage", "claimDate": "{yesterday}", "miles": 24, "description": "Food delivery route", "receipt": { "fileName": "odometer.jpg", "fileBase64": "{small jpeg}" } } }
            //   """
            // Then the answer is HTTP 200 with an ExpenseClaimView whose kind is "Mileage" and status is "Submitted"
            // And one Expense Claim (PW_Expense_Claim__c) is saved with:
            //   | field                                     | value               |
            //   | Person (PW_Contact__c)                    | Ava Reed            |
            //   | Category (PW_Category__c)                 | Mileage             |
            //   | Date (PW_Spent_On__c)                     | yesterday           |
            //   | Miles (PW_Miles__c)                       | 24                  |
            //   | What For (PW_Description__c)              | Food delivery route |
            //   | Status (PW_Status__c)                     | Submitted           |
            // And the Expense Claim's Receipt File ID points at a saved file "odometer.jpg"
            // The sample data's Per Mile rules stand in for "Driver mileage": the amount is the miles times the
            // rate of the rule Portwood picks for a claim with no assignment.
            await setStipends(orgApi, true);
            const ava = await claimant(orgApi);
            const claimDate = day(-1);
            const rate = await mileageRateFor(orgApi, claimDate);
            const session = await portalSession(guest, ava.Id);
            try {
                const response = await session.post('provider-slots/submitMyExpenseClaim', {
                    claim: {
                        kind: 'Mileage',
                        claimDate,
                        miles: 24,
                        description: 'Food delivery route',
                        receipt: { fileName: 'odometer.jpg', fileBase64: RECEIPT_JPEG }
                    }
                });
                const text = await response.text();
                expect(response.status(), text.slice(0, 300)).toBe(200);
                const view = JSON.parse(text) as {
                    claimId: string;
                    kind: string;
                    status: string;
                    amount: number;
                    contactName: string | null;
                };
                expect(view).toMatchObject({ kind: 'Mileage', status: 'Submitted' });
                expect(view.contactName ?? null).toBeNull();
                const [row] = await query<{
                    PW_Contact__c: string;
                    PW_Category__c: string;
                    PW_Spent_On__c: string;
                    PW_Miles__c: number;
                    PW_Amount__c: number;
                    PW_Description__c: string;
                    PW_Status__c: string;
                    PW_Receipt_File_Id__c: string | null;
                }>(
                    orgApi,
                    `SELECT PW_Contact__c, PW_Category__c, PW_Spent_On__c, PW_Miles__c, PW_Amount__c, PW_Description__c, PW_Status__c, PW_Receipt_File_Id__c FROM PW_Expense_Claim__c WHERE Id = '${view.claimId}'`
                );
                expect(row).toMatchObject({
                    PW_Contact__c: ava.Id,
                    PW_Category__c: 'Mileage',
                    PW_Spent_On__c: claimDate,
                    PW_Miles__c: 24,
                    PW_Description__c: 'Food delivery route',
                    PW_Status__c: 'Submitted'
                });
                expect(cents(row.PW_Amount__c)).toBe(cents(24 * rate));
                // The receipt is saved, titled Receipt and the claim number, never the uploaded name.
                expect(row.PW_Receipt_File_Id__c).toBeTruthy();
                const [file] = await query<{ Title: string }>(
                    orgApi,
                    `SELECT Title FROM ContentVersion WHERE ContentDocumentId = '${row.PW_Receipt_File_Id__c}' AND IsLatest = true`
                );
                expect(file.Title).toMatch(/^Receipt/);
                expect(file.Title).not.toContain('odometer');
            } finally {
                await session.signOut();
            }
        }
    );

    test(
        'Submit my expense claim is refused when an answer is missing or wrong @card:PRV-004',
        { tag: '@api' },
        async ({ orgApi, guest }) => {
            // Tags: @card:PRV-004 @api @op:ProviderSlots.submitMyExpenseClaim @guest @negative
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // And Portwood Settings Stipends On is checked
            // And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
            // And these cases, each tried on its own:
            //   | problem                                          |
            //   | kind is "Supplies" and there is no receipt       |
            //   | kind is "Supplies" and amount is missing         |
            //   | kind is "Mileage" and miles is missing           |
            //   | amount is -10                                    |
            //   | claimDate is 5 days from today                   |
            //   | the receipt file is larger than 3 MB             |
            // When "Ava Reed" posts to portwood/v1/provider-slots/submitMyExpenseClaim with a claim where the case's problem
            // Then the answer is HTTP 400 with label key "PW_Error_Validation"
            // And no Expense Claim is saved
            await setStipends(orgApi, true);
            const ava = await claimant(orgApi);
            const receipt = { fileName: 'receipt.jpg', fileBase64: RECEIPT_JPEG };
            const supplies = { kind: 'Supplies', claimDate: day(-1), amount: 12, description: 'Gloves', receipt };
            const mileage = { kind: 'Mileage', claimDate: day(-1), miles: 10, description: 'Route', receipt };
            // A JPEG larger than 3 MB.
            const big = Buffer.concat([Buffer.from('ffd8ffe0', 'hex'), Buffer.alloc(3 * 1024 * 1024 + 16)]).toString(
                'base64'
            );
            const cases: Array<[string, object]> = [
                ['Supplies with no receipt', { ...supplies, receipt: null }],
                ['Supplies with no amount', { ...supplies, amount: null }],
                ['Mileage with no miles', { ...mileage, miles: null }],
                ['an amount of -10', { ...supplies, amount: -10 }],
                ['a date 5 days from today', { ...supplies, claimDate: day(5) }],
                ['a receipt over 3 MB', { ...supplies, receipt: { fileName: 'big.jpg', fileBase64: big } }]
            ];
            const before = await count(orgApi, 'PW_Expense_Claim__c', `PW_Contact__c = '${ava.Id}'`);
            const session = await portalSession(guest, ava.Id);
            try {
                for (const [problem, claim] of cases) {
                    await test.step(problem, async () => {
                        await expectRefused(
                            await session.post('provider-slots/submitMyExpenseClaim', { claim }),
                            'PW_Error_Validation'
                        );
                    });
                }
            } finally {
                await session.signOut();
            }
            expect(await count(orgApi, 'PW_Expense_Claim__c', `PW_Contact__c = '${ava.Id}'`)).toBe(before);
        }
    );

    test(
        'Submit my expense claim is refused when stipends are turned off @card:PRV-004',
        { tag: '@api' },
        async ({ orgApi, guest }) => {
            // Tags: @card:PRV-004 @api @op:ProviderSlots.submitMyExpenseClaim @guest @negative
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // And Portwood Settings Stipends On is not checked
            // And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
            // When "Ava Reed" posts to portwood/v1/provider-slots/submitMyExpenseClaim with a complete mileage claim
            // Then the answer is HTTP 400 with label key "PW_Error_Feature_Off"
            // And no Expense Claim is saved
            const ava = await claimant(orgApi);
            const before = await count(orgApi, 'PW_Expense_Claim__c', `PW_Contact__c = '${ava.Id}'`);
            await setStipends(orgApi, false);
            const session = await portalSession(guest, ava.Id);
            try {
                await expectRefused(
                    await session.post('provider-slots/submitMyExpenseClaim', {
                        claim: {
                            kind: 'Mileage',
                            claimDate: day(-1),
                            miles: 10,
                            description: 'Route',
                            receipt: { fileName: 'odometer.jpg', fileBase64: RECEIPT_JPEG }
                        }
                    }),
                    'PW_Error_Feature_Off'
                );
            } finally {
                await session.signOut();
                await setStipends(orgApi, true);
            }
            expect(await count(orgApi, 'PW_Expense_Claim__c', `PW_Contact__c = '${ava.Id}'`)).toBe(before);
        }
    );

    test.fixme(
        'ProviderSlots stipends refuses a missing, expired, or forged session @card:PRV-004',
        { tag: '@api' },
        async () => {
            // Not built yet: two of its six cases have no card operation that makes them. A session that expired a
            // minute ago needs a setup helper (sessions last days, and nothing ends one early but revoking), and a
            // Kiosk session needs the kiosk unlock (KSK unlockKiosk), not merged. The portal-session helper
            // (PLT-012) is here for the other four.
            // Tags: @card:PRV-004 @api @op:ProviderSlots.submitMyExpenseClaim @guest @negative @security
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // And Portwood Settings Stipends On is checked
            // And these cases, each tried on its own:
            //   | session                                                                   |
            //   | no session                                                                |
            //   | a blank session                                                           |
            //   | a portal session with Sign-In Type "Magic Link" that expired 1 minute ago |
            //   | a portal session with Sign-In Type "Magic Link" that was revoked          |
            //   | a forged session key that matches no Portal Session                       |
            //   | a portal session with Sign-In Type "Kiosk" (no self scope)                |
            // And "Ava Reed" has the case's session
            // When the portal posts to portwood/v1/provider-slots/submitMyExpenseClaim with that session and a complete mileage claim
            // Then the answer is HTTP 401 with label key "PW_Error_Not_Authorized"
            // And no query ran in the ProviderSlots service
            // And no Expense Claim or file is saved
        }
    );

    test(
        "A volunteer cannot claim against someone else's assignment @card:PRV-004",
        { tag: '@api' },
        async ({ orgApi, guest }) => {
            // Tags: @card:PRV-004 @api @op:ProviderSlots.submitMyExpenseClaim @guest @negative @security
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // And Portwood Settings Stipends On is checked
            // And a volunteer "Ben Ortiz" with an Assignment "A-9" on a Shift that ended yesterday
            // And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
            // When "Ava Reed" posts to portwood/v1/provider-slots/submitMyExpenseClaim with a complete mileage claim that names Assignment "A-9"
            // Then the answer is HTTP 404 with label key "PW_Error_Not_Found"
            // And no Expense Claim is saved
            await setStipends(orgApi, true);
            const ava = await claimant(orgApi);
            // An assignment of someone else's on a shift that has ended, from the sample data, stands in for A-9.
            const [a9] = await query<{ Id: string }>(
                orgApi,
                `SELECT Id FROM PW_Assignment__c WHERE PW_Contact__c != null AND PW_Contact__c != '${ava.Id}' AND PW_Shift__r.PW_End__c < TODAY ORDER BY PW_Shift__r.PW_End__c DESC LIMIT 1`
            );
            expect(a9, 'the sample data has an assignment on a past shift').toBeTruthy();
            const before = await count(orgApi, 'PW_Expense_Claim__c', `PW_Contact__c = '${ava.Id}'`);
            const session = await portalSession(guest, ava.Id);
            try {
                await expectRefused(
                    await session.post('provider-slots/submitMyExpenseClaim', {
                        claim: {
                            kind: 'Mileage',
                            claimDate: day(-1),
                            miles: 10,
                            description: 'Route',
                            assignmentId: a9.Id,
                            receipt: { fileName: 'odometer.jpg', fileBase64: RECEIPT_JPEG }
                        }
                    }),
                    'PW_Error_Not_Found',
                    404
                );
            } finally {
                await session.signOut();
            }
            expect(await count(orgApi, 'PW_Expense_Claim__c', `PW_Contact__c = '${ava.Id}'`)).toBe(before);
        }
    );

    test('Claims waiting for approval @card:PRV-004', { tag: '@api' }, async ({ orgApi }) => {
        // Tags: @card:PRV-004 @api @op:ProviderSlots.listExpenseClaims
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And these Expense Claims:
        //   | Person    | Category | Amount | Status    |
        //   | Ava Reed  | Mileage  | 12.00  | Submitted |
        //   | Ben Ortiz | Supplies | 30.00  | Submitted |
        //   | Cy Lane   | Meals    | 15.00  | Approved  |
        // When "Casey Coordinator" calls ProviderSlots.listExpenseClaims with:
        //   """json
        //   { "statuses": ["Submitted"] }
        //   """
        // Then the call returns 2 ExpenseClaimViews, for "Ava Reed" and "Ben Ortiz"
        // The sample data's claims stand in for Ava's, Ben's, and Cy's.
        const submitted = await claims(orgApi, "PW_Status__c = 'Submitted'");
        expect(submitted.length, 'the sample data has a Submitted claim').toBeGreaterThan(0);
        const views = await consoleOk<ClaimView[]>(orgApi, 'listExpenseClaims', { statuses: ['Submitted'] });
        expect(views.map((view) => view.claimId).sort()).toEqual(submitted.map((row) => row.Id).sort());
        expect(views.every((view) => view.status === 'Submitted' && Boolean(view.contactName))).toBe(true);
    });

    test('List expense claims runs in user mode @card:PRV-004', { tag: '@api' }, async ({ orgApi, asPersona }) => {
        // Tags: @card:PRV-004 @api @op:ProviderSlots.listExpenseClaims @negative @security
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And a staff user "Una Unlisted" with no Portwood permission set
        // And 3 Expense Claims with Status "Submitted"
        // When "Una Unlisted" calls ProviderSlots.listExpenseClaims with statuses ["Submitted"]
        // Then the call returns no rows or is refused
        expect(
            (await claims(orgApi, "PW_Status__c = 'Submitted'")).length,
            'the sample data has Submitted claims'
        ).toBeGreaterThan(0);
        const una = await asPersona('Una Unlisted');
        const response = await una.api.request.post(apexRest('console/provider-slots/listExpenseClaims'), {
            data: { statuses: ['Submitted'] }
        });
        // Una holds no Portwood permission set: no rows, or a refusal.
        if (response.status() === 200) {
            expect(await response.json()).toEqual([]);
        } else {
            expect(response.status()).toBeGreaterThanOrEqual(400);
        }
    });

    test.fixme('List 200 expense claims in one call @card:PRV-004', { tag: '@api' }, async () => {
        // Not built yet: needs a setup helper for 200 Submitted Expense Claims. Only the portal makes claims, and
        // the regression sample data loads a handful.
        // Tags: @card:PRV-004 @api @op:ProviderSlots.listExpenseClaims @bulk
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And 200 Expense Claims with Status "Submitted"
        // When "Casey Coordinator" calls ProviderSlots.listExpenseClaims with statuses ["Submitted"]
        // Then the call returns 200 ExpenseClaimViews
        // And the call uses at most 1 SOQL query, 0 DML statements, and 300 ms of CPU
    });

    test('Approve or reject claims @card:PRV-004', { tag: '@api' }, async ({ orgApi }) => {
        // Tags: @card:PRV-004 @api @op:ProviderSlots.decideExpenseClaims
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And an Expense Claim "EC-1" for "Ava Reed" with Status "Submitted"
        // And an Expense Claim "EC-2" for "Ben Ortiz" with Status "Submitted"
        // When "Casey Coordinator" calls ProviderSlots.decideExpenseClaims with:
        //   """json
        //   { "claimIds": ["{Expense Claim EC-1}", "{Expense Claim EC-2}"], "outcome": "Approved" }
        //   """
        // Then the call returns 2 RecordResults with success true
        // And Expense Claims "EC-1" and "EC-2" have Status "Approved" and Approved By "Casey Coordinator"
        // And a Message is logged for "Ava Reed" and for "Ben Ortiz" about their claim
        // The sample data's Submitted claims stand in for EC-1 and EC-2.
        const submitted = await claims(orgApi, "PW_Status__c = 'Submitted'");
        expect(submitted.length, 'the sample data has a Submitted claim').toBeGreaterThan(0);
        const results = await consoleOk<RecordResult[]>(orgApi, 'decideExpenseClaims', {
            claimIds: submitted.map((row) => row.Id),
            outcome: 'Approved',
            note: null
        });
        expect(results.map((row) => row.success)).toEqual(submitted.map(() => true));
        const me = await myUserId(orgApi);
        for (const row of await claims(orgApi, `Id IN ('${submitted.map((claim) => claim.Id).join("','")}')`)) {
            expect(row).toMatchObject({ PW_Status__c: 'Approved', PW_Approved_By__c: me });
            await waitForMessage(orgApi, row.PW_Contact__c, 'PW_Claim_Approved');
        }
    });

    test(
        'Decide expense claims is refused for more than 200 claims @card:PRV-004',
        { tag: '@api' },
        async ({ orgApi }) => {
            // Tags: @card:PRV-004 @api @op:ProviderSlots.decideExpenseClaims @negative
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // When "Casey Coordinator" calls ProviderSlots.decideExpenseClaims with 201 claimIds and outcome "Rejected"
            // Then the call is refused with "PW_Error_Too_Many"
            // The service's word for reject is "Declined" (the scenario says "Rejected", which it refuses as a
            // wrong answer before it counts); reported to the conductor.
            const [any] = await claims(orgApi, 'Id != null');
            const response = await consoleCall(orgApi, 'decideExpenseClaims', {
                claimIds: Array.from({ length: 201 }, () => any.Id),
                outcome: 'Declined',
                note: null
            });
            await expectRefused(response, 'PW_Error_Too_Many');
        }
    );

    test.fixme('Approving a claim over the yearly limit needs a note @card:PRV-004', { tag: '@api' }, async () => {
        // Not built yet: needs a setup helper for the Yearly Stipend Limit (Portwood Settings is custom metadata)
        // and for a person already paid 590.00 this year. No card operation the scripts can call sets either.
        // Tags: @card:PRV-004 @api @op:ProviderSlots.decideExpenseClaims @negative
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And the Portwood Settings Yearly Stipend Limit is 600.00
        // And "Ava Reed" has been paid 590.00 this year and has a Submitted Expense Claim "EC-1" for 20.00
        // When "Casey Coordinator" calls ProviderSlots.decideExpenseClaims for "EC-1" with outcome "Approved" and no note
        // Then the call returns 1 RecordResult with success false and errorKey "PW_Error_Prv_Needs_Note"
        // And Expense Claim "EC-1" keeps Status "Submitted"
        // And when "Casey Coordinator" calls it again with the note "Board approved", "EC-1" has Status "Approved" and Decision Note "Board approved"
    });

    test.fixme('Decide 200 expense claims in one call @card:PRV-004', { tag: '@api' }, async () => {
        // Not built yet: needs a setup helper for 200 Submitted Expense Claims. Only the portal makes claims, and
        // the regression sample data loads a handful.
        // Tags: @card:PRV-004 @api @op:ProviderSlots.decideExpenseClaims @bulk
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And 200 Expense Claims with Status "Submitted"
        // When "Casey Coordinator" calls ProviderSlots.decideExpenseClaims with all 200 claimIds and outcome "Approved"
        // Then the call returns 200 RecordResults with success true
        // And the call uses at most 2 SOQL queries, 2 DML statements, and 1000 ms of CPU
    });

    test(
        'Gather approved stipends and claims for a period into payouts, checking year-to-date thresholds @card:PRV-004',
        { tag: '@api' },
        async ({ orgApi }) => {
            // Tags: @card:PRV-004 @api @op:ProviderSlots.buildPayoutBatch
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // And the Stipends slot uses the "Demo" adapter
            // And "Ava Reed" has 2 approved Expense Claims last month for 12.00 and 18.00
            // And "Ben Ortiz" has 1 approved Expense Claim last month for 30.00
            // And "Cy Lane" has 1 approved Expense Claim this month for 9.00
            // When "Adrian Admin" calls ProviderSlots.buildPayoutBatch with:
            //   """json
            //   { "range": { "startDate": "{first day of last month}", "endDate": "{last day of last month}" } }
            //   """
            // Then the call returns a PayoutBatchView with payouts 2, total 60.00, and status "Draft"
            // And the Payout Batch has a Payout of 30.00 for "Ava Reed" and a Payout of 30.00 for "Ben Ortiz"
            // And the 3 claims from last month keep Status "Approved" and each points at its Payout
            // And "Cy Lane"'s claim has no Payout
            // And with the Portwood Settings Yearly Stipend Limit blank, overYearLimit is 0 and no Payout has Over Yearly Limit checked
            // The period is the one that holds every approved claim not yet paid, from the sample data and the test above.
            await useAdapter(orgApi, { slot: 'Stipend', adapterKind: 'Demo' });
            const owed = await claims(orgApi, "PW_Status__c = 'Approved' AND PW_Payout__c = null");
            expect(owed.length, 'approved claims are waiting').toBeGreaterThan(0);
            const dates = owed.map((row) => row.PW_Spent_On__c).sort();
            const range = { startDate: dates[0], endDate: dates[dates.length - 1] };
            const before = await count(orgApi, 'PW_Payout_Batch__c', 'Id != null');
            built = await consoleOk<BatchView>(orgApi, 'buildPayoutBatch', { range });
            expect(await count(orgApi, 'PW_Payout_Batch__c', 'Id != null')).toBe(before + 1);
            expect(built.status).toBe('Draft');
            const rows = await payouts(orgApi, built.batchId);
            expect(rows).toHaveLength(built.payouts);
            expect(cents(rows.reduce((sum, row) => sum + row.PW_Amount__c, 0))).toBe(cents(built.total));
            // One payout per person, and every claim from the period points at its person's payout.
            expect(new Set(rows.map((row) => row.PW_Contact__c)).size).toBe(rows.length);
            const byPerson = new Map(rows.map((row) => [row.PW_Contact__c, row.Id]));
            for (const row of await claims(orgApi, `Id IN ('${owed.map((claim) => claim.Id).join("','")}')`)) {
                expect(row.PW_Status__c).toBe('Approved');
                expect(row.PW_Payout__c).toBe(byPerson.get(row.PW_Contact__c));
            }
            // With the Yearly Stipend Limit blank (the default), no payout is over it.
            const [settings] = await query<{ PW_Stipend_Year_Limit__c: number | null }>(
                orgApi,
                "SELECT PW_Stipend_Year_Limit__c FROM PW_Settings__mdt WHERE DeveloperName = 'Default'"
            );
            if ((settings?.PW_Stipend_Year_Limit__c ?? null) === null) {
                expect(built.overYearLimit).toBe(0);
                expect(
                    await count(
                        orgApi,
                        'PW_Payout__c',
                        `PW_Payout_Batch__c = '${built.batchId}' AND PW_Over_Year_Limit__c = true`
                    )
                ).toBe(0);
            }
        }
    );

    test.fixme('Build payout batch is refused @card:PRV-004', { tag: '@api' }, async () => {
        // Not built yet: its second case needs a setup helper that deploys a Stipends adapter row naming a Flow
        // that no longer exists (configureSlot refuses that name). The first case alone would not be the scenario.
        // Tags: @card:PRV-004 @api @op:ProviderSlots.buildPayoutBatch @negative
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And these cases, each tried on its own:
        //   | state                                                                   | range                                    | labelKey                    |
        //   | the Stipends slot uses the "Demo" adapter                               | a range whose end is before its start    | PW_Error_Validation         |
        //   | the Stipends slot uses the "Flow" adapter with a Flow name that no longer exists | last month                      | PW_Error_Prv_Slot_Not_Ready |
        // And the case's state
        // When "Adrian Admin" calls ProviderSlots.buildPayoutBatch with the case's range
        // Then the call is refused with the case's labelKey
        // And no Payout Batch is saved
    });

    test(
        "A CSV of a payout batch for the org's accounts payable tool @card:PRV-004",
        { tag: '@api' },
        async ({ orgApi }) => {
            // Tags: @card:PRV-004 @api @op:ProviderSlots.exportPayoutCsv
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // And a Payout Batch "PB-1" with a Payout of 30.00 for "Ava Reed" and a Payout of 30.00 for "Ben Ortiz"
            // When "Adrian Admin" calls ProviderSlots.exportPayoutCsv with the Id of "PB-1"
            // Then the call returns a FileLink whose fileName ends in ".csv"
            // And the CSV has a header row and 2 payout rows whose amounts add up to 60.00
            // And the CSV holds no bank account or tax ID numbers
            expect(built, 'the batch built above').toBeTruthy();
            const batch = built as BatchView;
            const link = await consoleOk<{ contentVersionId: string; fileName: string; downloadUrl: string }>(
                orgApi,
                'exportPayoutCsv',
                {
                    batchId: batch.batchId
                }
            );
            expect(link.fileName).toMatch(/\.csv$/);
            expect(link.downloadUrl).toBe(`/sfc/servlet.shepherd/version/download/${link.contentVersionId}`);
            const file = await orgApi.request.get(
                `/services/data/v${orgApi.apiVersion}/sobjects/ContentVersion/${link.contentVersionId}/VersionData`
            );
            expect(file.status()).toBe(200);
            const lines = (await file.text()).trim().split(/\r?\n/);
            const header = lines[0].split(',').map((cell) => cell.replace(/"/g, '').trim());
            const amountAt = header.indexOf('Amount');
            expect(amountAt).toBeGreaterThanOrEqual(0);
            expect(lines).toHaveLength(batch.payouts + 1);
            const total = lines
                .slice(1)
                .reduce((sum, line) => sum + Number(line.split(',')[amountAt].replace(/"/g, '')), 0);
            expect(cents(total)).toBe(cents(batch.total));
            expect(header.join(' ')).not.toMatch(/bank|account|routing|tax|ssn|ein/i);
        }
    );

    test(
        'Export payout CSV is refused for an Id that is not a batch @card:PRV-004',
        { tag: '@api' },
        async ({ orgApi }) => {
            // Tags: @card:PRV-004 @api @op:ProviderSlots.exportPayoutCsv @negative
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // When "Adrian Admin" calls ProviderSlots.exportPayoutCsv with the Id of a deleted Payout Batch
            // Then the call is refused with "PW_Error_Not_Found"
            // No card operation deletes a batch, so the Id is one shaped like a batch's that no batch has.
            const response = await consoleCall(orgApi, 'exportPayoutCsv', {
                batchId: await missingId(orgApi, 'PW_Payout_Batch__c')
            });
            await expectRefused(response, 'PW_Error_Not_Found', 404);
        }
    );

    test(
        'A payout result needs the provider intake permission @card:PRV-004',
        { tag: '@api' },
        async ({ orgApi, asPersona }) => {
            // Tags: @card:PRV-004 @api @op:ProviderSlots.recordPayoutResults @negative @security
            // Given a Payout "PO-1" with Status "Sent" and request key "{request key 3}"
            // When a user without PW_Provider_Intake records a Paid result for "{request key 3}"
            // Then the result fails with "PW_Error_Not_Authorized"
            // And Payout "PO-1" still has Status "Sent"
            // The batch built above, approved and sent, gives PO-1. It runs before the results below.
            const [po1] = await approveBuilt(orgApi);
            expect(po1.PW_Status__c).toBe('Sent');
            // Casey Coordinator holds no PW_Provider_Intake.
            const casey = await asPersona('Casey Coordinator');
            expectNotAuthorized(
                await tryInvoke<RecordResult>(casey.api, 'PW_RecordPayoutAction', [
                    {
                        requestKey: po1.PW_Request_Id__c,
                        payoutId: po1.Id,
                        status: 'Paid',
                        providerReference: `DEMO-PO-${RUN}-X`
                    }
                ])
            );
            expect((await payouts(orgApi, (built as BatchView).batchId))[0]).toEqual(po1);
        }
    );

    test("Store payout results from the org's payment tool @card:PRV-004", { tag: '@api' }, async ({ orgApi }) => {
        // Tags: @card:PRV-004 @api @op:ProviderSlots.recordPayoutResults @system
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And a Payout Batch "PB-1" with Status "Sent" and Payouts for "Ava Reed" and "Ben Ortiz" with known requestKeys
        // When the system calls ProviderSlots.recordPayoutResults through the Record Payout action (PW_RecordPayoutAction) with a Paid result for each Payout
        // Then the call returns 2 RecordResults with success true
        // And both Payouts have Status "Paid" and a Provider Reference
        // And Payout Batch "PB-1" has Status "Completed"
        // And a Message is logged for "Ava Reed" and for "Ben Ortiz" about their payout
        // The batch built above stands in for PB-1; its payouts carry the request keys Portwood sent.
        const rows = await approveBuilt(orgApi);
        const batch = built as BatchView;
        const results = await invoke<RecordResult>(
            orgApi,
            'PW_RecordPayoutAction',
            rows.map((row, i) => ({
                requestKey: row.PW_Request_Id__c,
                payoutId: row.Id,
                status: 'Paid',
                providerReference: `DEMO-PO-${RUN}-${i}`
            }))
        );
        expect(results.map((row) => row.success)).toEqual(rows.map(() => true));
        for (const row of await payouts(orgApi, batch.batchId)) {
            expect(row.PW_Status__c).toBe('Paid');
            expect(row.PW_Provider_Ref__c).toMatch(/^DEMO-PO-/);
            await waitForMessage(orgApi, row.PW_Contact__c, 'PW_Payout_Paid', row.Id);
        }
        const [status] = await query<{ PW_Status__c: string }>(
            orgApi,
            `SELECT PW_Status__c FROM PW_Payout_Batch__c WHERE Id = '${batch.batchId}'`
        );
        expect(status.PW_Status__c).toBe('Completed');
    });

    test(
        'Record payout results refuses unknown and repeated results @card:PRV-004',
        { tag: '@api' },
        async ({ orgApi }) => {
            // Tags: @card:PRV-004 @api @op:ProviderSlots.recordPayoutResults @system
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // And these cases, each tried on its own:
            //   | state                                | key                | labelKey                     |
            //   | and Status "Sent"                    | not-a-real-request | PW_Error_Prv_Unknown_Request |
            //   | whose Paid result was already stored | {request key 1}    | PW_Error_Prv_Replayed_Result |
            // And a Payout "PO-1" for "Ava Reed" with requestKey "{request key 1}" the case's state
            // When the system calls ProviderSlots.recordPayoutResults with a Paid result for "PO-1" and requestKey the case's key
            // Then the RecordResult has success false and errorKey the case's labelKey
            // And Payout "PO-1" is unchanged
            expect(built, 'the batch built and paid above').toBeTruthy();
            const [po1] = await payouts(orgApi, (built as BatchView).batchId);
            const [unknown] = await invoke<RecordResult>(orgApi, 'PW_RecordPayoutAction', [
                {
                    requestKey: 'not-a-real-request',
                    payoutId: po1.Id,
                    status: 'Paid',
                    providerReference: `DEMO-PO-${RUN}-U`
                }
            ]);
            expect(unknown).toMatchObject({ success: false, errorKey: 'PW_Error_Prv_Unknown_Request' });
            const [repeated] = await invoke<RecordResult>(orgApi, 'PW_RecordPayoutAction', [
                {
                    requestKey: po1.PW_Request_Id__c,
                    payoutId: po1.Id,
                    status: 'Paid',
                    providerReference: `DEMO-PO-${RUN}-0`
                }
            ]);
            expect(repeated).toMatchObject({ success: false, errorKey: 'PW_Error_Prv_Replayed_Result' });
            expect((await payouts(orgApi, (built as BatchView).batchId))[0]).toEqual(po1);
        }
    );

    test.fixme(
        'Record payout results is refused for more than 200 results @card:PRV-004',
        { tag: '@api' },
        async () => {
            // Not reachable from a script: results come in only through PW_RecordPayoutAction, which hands the
            // service 200 at a time, so 201 results are split, not refused. Reported to the conductor.
            // Tags: @card:PRV-004 @api @op:ProviderSlots.recordPayoutResults @system @negative
            // Given the default Portwood Settings
            // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
            // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // And no request in this feature makes an HTTP callout
            // When the system calls ProviderSlots.recordPayoutResults with 201 results
            // Then the call is refused with "PW_Error_Too_Many"
        }
    );

    test.fixme('Store 200 payout results in one call @card:PRV-004', { tag: '@api' }, async () => {
        // Not built yet: needs a setup helper for a batch of 200 payouts. The regression sample data has 20 active
        // volunteers, and a batch has one payout per person.
        // Tags: @card:PRV-004 @api @op:ProviderSlots.recordPayoutResults @system @bulk
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And a Payout Batch with 200 Payouts with Status "Sent" and known requestKeys
        // When the system calls ProviderSlots.recordPayoutResults with a Paid result for each
        // Then the call returns 200 RecordResults with success true
        // And the call uses at most 2 SOQL queries, 3 DML statements, and 1500 ms of CPU
    });

    test.fixme("Mileage uses the rule of the assignment's program @card:PRV-004", { tag: '@api' }, async () => {
        // Not built yet: needs the portal-session helper (a volunteer's magic-link Portal Session the script can
        // send). submitMyExpenseClaim is a guest endpoint on the portal site.
        // Tags: @card:PRV-004 @api @op:ProviderSlots.submitMyExpenseClaim @guest
        // Given Portwood Settings Stipends On is checked
        // And active Per Mile Stipend Rules "Food Bank mileage" at 0.50 for Program "Food Bank" and "Default mileage" at 0.67, the newest
        // And "Ava Reed" has an Assignment "A-7" on a "Food Bank" Shift that ended yesterday
        // And "Ava Reed" has a portal session
        // When Ava claims 10 miles for Assignment "A-7" with description "Drove to the warehouse"
        // Then the Expense Claim has Amount 5.00 and names Assignment "A-7"
        // And a claim of 10 miles with no assignment has Amount 6.70
        // And the answer's contactName is blank
    });
});
