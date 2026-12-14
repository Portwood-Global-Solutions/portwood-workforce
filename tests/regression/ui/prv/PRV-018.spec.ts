// Regression script for PRV-018 (UI, through the screens): Approve a payout batch before it is paid.
// Skeleton written by tools/generators/regression from the @card:PRV-018 scenarios in
// score/acceptance/prv.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).
//
// The runner signs in as the org's admin, who holds PW_Manage_Payouts like "Casey Coordinator". A batch
// is never inserted by hand (A32), so each test uses a Draft batch the org already has (built from the
// sample data with Build a payout); without one the test waits as fixme. Axe runs on the same screens in
// ApprovePayoutBatch.test.tsx (Vitest), which also covers 200 payouts a page.

import type { Page } from '@playwright/test';
import { expect, test } from '../../lib/fixtures.ts';
import { openConsole } from '../../lib/console.ts';
import { errorLabel, label } from '../../lib/labels.ts';
import type { OrgApi } from '../../../journeys/lib/org-auth.ts';

const NEEDS_SAMPLE_DATA =
    'No Draft payout batch with payouts: approved claims and attended shifts in the sample data need SET-017 (the scratch-only seed loader)';

function escaped(text: string): string {
    return text.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
}

async function query<T>(api: OrgApi, soql: string): Promise<T[]> {
    const response = await api.request.get(`/services/data/v${api.apiVersion}/query`, { params: { q: soql } });
    const text = await response.text();
    expect(response.status(), `query answered: ${text.slice(0, 300)}`).toBe(200);
    return (JSON.parse(text) as { records: T[] }).records;
}

/** The newest Draft batch with payouts, or with a payout over the yearly limit. */
async function draftBatch(api: OrgApi, overLimit = false): Promise<string | undefined> {
    const where = overLimit
        ? "PW_Payout_Batch__r.PW_Status__c = 'Draft' AND PW_Over_Year_Limit__c = true"
        : "PW_Payout_Batch__r.PW_Status__c = 'Draft'";
    const [row] = await query<{ PW_Payout_Batch__c: string }>(
        api,
        `SELECT PW_Payout_Batch__c FROM PW_Payout__c WHERE ${where} ORDER BY PW_Payout_Batch__r.CreatedDate DESC LIMIT 1`
    );
    return row?.PW_Payout_Batch__c;
}

async function sendRequests(api: OrgApi, batchId: string): Promise<number> {
    const rows = await query<{ Id: string }>(
        api,
        'SELECT Id FROM PW_Provider_Outbox__c WHERE PW_Record_Id__c IN ' +
            `(SELECT Id FROM PW_Payout__c WHERE PW_Payout_Batch__c = '${batchId}') AND PW_Action__c = 'Send'`
    );
    return rows.length;
}

function approveButton(page: Page) {
    return page.getByRole('button', { name: label('stipendsScreen.batch.approve') });
}

async function expectApproved(page: Page): Promise<void> {
    await expect(page.getByText(label('stipendsScreen.batch.approved'))).toBeVisible();
    await expect(page.getByText(label('stipendsScreen.batchStatus.approved'), { exact: true })).toBeVisible();
}

test.describe('PRV-018 Approve a payout batch before it is paid', () => {
    test(
        'A coordinator approves a payout batch and it is sent @card:PRV-018',
        { tag: '@ui' },
        async ({ page, org, orgApi: api }) => {
            // Tags: @card:PRV-018 @api @ui @op:ProviderSlots.approvePayoutBatch
            // Given the Stipends slot uses the "Demo" adapter (PRV-018.spec.ts in the API scripts sets it)
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a Draft Payout Batch "PB-5" with Pending Payouts for "Ava Reed" and "Ben Ortiz"
            const pb5 = await draftBatch(api);
            test.fixme(pb5 === undefined, NEEDS_SAMPLE_DATA);
            const batchId = pb5 ?? '';
            // And "Casey Coordinator" is signed in to the Console
            // When "Casey Coordinator" opens the Console at "#/stipends/batches", opens "PB-5", and clicks the blue Approve and send button, and confirms
            await openConsole(page, org, 'stipends/batches');
            await page.locator(`a[href*="${batchId}"]`).click();
            await approveButton(page).click();
            const dialog = page.getByRole('dialog');
            await dialog.getByRole('button', { name: label('stipendsScreen.batch.confirmYes') }).click();
            // Then the batch shows as Approved, in words and with an icon
            await expectApproved(page);
            // And ProviderSlots.approvePayoutBatch was called once, and 2 Outgoing Provider Requests with Action "Send" are saved
            const notHeld = await query<{ Id: string }>(
                api,
                `SELECT Id FROM PW_Payout__c WHERE PW_Payout_Batch__c = '${batchId}' AND PW_Over_Year_Limit__c = false`
            );
            expect(await sendRequests(api, batchId), 'One Send request per payout not held').toBe(notHeld.length);
        }
    );

    test(
        'Payouts over the yearly limit stay held unless a note says why @card:PRV-018',
        { tag: '@ui' },
        async ({ page, org, orgApi: api }) => {
            // Tags: @card:PRV-018 @ui @op:ProviderSlots.approvePayoutBatch @negative
            // Given a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a Draft Payout Batch "PB-6" with a Payout for "Ben Ortiz" that has Over Yearly Limit checked
            const pb6 = await draftBatch(api, true);
            test.fixme(pb6 === undefined, NEEDS_SAMPLE_DATA);
            const batchId = pb6 ?? '';
            // And "Casey Coordinator" is signed in to the Console
            // When "Casey Coordinator" opens "PB-6" on the Stipends screen
            await openConsole(page, org, `stipends/batch/${batchId}`);
            // Then "Ben Ortiz"'s payout is marked over the yearly limit, in words and with an icon, and held
            const held = page.getByRole('table').first();
            await expect(held.getByText(label('stipendsScreen.batch.held')).first()).toBeVisible();
            await expect(held.locator('.pw-badge svg').first()).toBeVisible();
            // When "Casey Coordinator" checks Send the held ones too and leaves the note blank, then clicks Approve and send
            await page.getByRole('checkbox', { name: label('stipendsScreen.batch.sendHeld') }).check();
            await approveButton(page).click();
            // Then the PW_Error_Prv_Needs_Note message shows in plain words next to the note, and nothing is sent
            const note = page.getByRole('textbox', {
                name: new RegExp(`^${escaped(label('stipendsScreen.batch.note'))}`)
            });
            await expect(note).toHaveAccessibleDescription(new RegExp(escaped(errorLabel('PW_Error_Prv_Needs_Note'))));
            await expect(page.getByRole('dialog')).toHaveCount(0);
            const [batch] = await query<{ PW_Status__c: string }>(
                api,
                `SELECT PW_Status__c FROM PW_Payout_Batch__c WHERE Id = '${batchId}'`
            );
            expect(batch.PW_Status__c, 'Still not sent').toBe('Draft');
            expect(await sendRequests(api, batchId), 'Nothing sent').toBe(0);
        }
    );

    test(
        'Approve batch works with the keyboard alone @card:PRV-018',
        { tag: '@ui' },
        async ({ page, org, orgApi: api }) => {
            // Tags: @card:PRV-018 @ui @op:ProviderSlots.approvePayoutBatch @a11y
            // Given a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a Draft Payout Batch "PB-7" with 200 Pending Payouts
            const pb7 = await draftBatch(api);
            test.fixme(pb7 === undefined, NEEDS_SAMPLE_DATA);
            // And "Casey Coordinator" is signed in to the Console
            await openConsole(page, org, `stipends/batch/${pb7 ?? ''}`);
            // When "Casey Coordinator" opens "PB-7" and approves it using only the keyboard
            const approve = approveButton(page);
            await approve.waitFor();
            for (
                let presses = 0;
                presses < 600 && !(await approve.evaluate((el) => el === document.activeElement));
                presses++
            ) {
                await page.keyboard.press('Tab');
                // Then every control is reachable with visible focus
                const visible = await page.evaluate(() => document.activeElement?.matches(':focus-visible') ?? false);
                expect(visible, 'Focus is visible on every control').toBe(true);
            }
            await expect(approve).toBeFocused();
            await page.keyboard.press('Enter');
            const yes = page
                .getByRole('dialog')
                .getByRole('button', { name: label('stipendsScreen.batch.confirmYes') });
            await yes.waitFor();
            for (
                let presses = 0;
                presses < 5 && !(await yes.evaluate((el) => el === document.activeElement));
                presses++
            ) {
                await page.keyboard.press('Tab');
            }
            await expect(yes).toBeFocused();
            await page.keyboard.press('Enter');
            // And the list of 200 payouts stays usable (axe runs in ApprovePayoutBatch.test.tsx)
            await expectApproved(page);
            await expect(page.getByRole('table').last().getByRole('row').nth(1)).toBeVisible();
        }
    );
});
