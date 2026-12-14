// Screenshots for docs/how-to/pay-stipends-and-expenses.md.
// Retake: npm run docs:screenshots -- --org <alias> --article pay-stipends-and-expenses
// Step 2 picks a claim but does not approve it, so no one gets a message.
// Step 5 publishes one payout batch for last month in the fresh scratch org.

import type { Page } from '@playwright/test';
import { test } from '../lib/fixtures.ts';
import { captureStep } from '../lib/capture.ts';

const SLUG = 'pay-stipends-and-expenses';
const LIST = '{{org}}/app/c__PW_Console#/stipends';
const PAYOUT = '{{org}}/app/c__PW_Console#/stipends/payout';

async function stepReady(page: Page, stepId: string): Promise<void> {
    await page.locator(`form[data-pw-wizard-step="${stepId}"][data-pw-state="ready"]`).waitFor();
}

test(`pay stipends and expenses @article:${SLUG}`, async ({ page, org }) => {
    // Step 1: the claims to check.
    await org.open(LIST);
    await page.getByRole('heading', { level: 1, name: 'Stipends and expenses' }).waitFor();
    await page.getByRole('table').waitFor();
    await captureStep(page, SLUG, 1, { highlight: page.getByRole('table') });

    // Step 2: pick a claim; the picked bar shows Approve and Reject.
    await page
        .getByRole('checkbox', { name: /^Pick the claim/ })
        .first()
        .check();
    await page.getByLabel(/^Note for the person/).fill('Thanks for your help');
    await captureStep(page, SLUG, 2, { highlight: page.getByRole('button', { name: /^Approve/ }) });

    // Step 3: the dates the payout covers (last month by default).
    await org.open(PAYOUT);
    await stepReady(page, 'range');
    await captureStep(page, SLUG, 3, { highlight: page.getByRole('button', { name: 'Next', exact: true }) });

    // Step 4: the check step.
    await page.getByRole('button', { name: 'Next', exact: true }).click();
    const publish = page.getByRole('button', { name: 'Publish', exact: true });
    await publish.waitFor();
    await captureStep(page, SLUG, 4, { highlight: publish });

    // Step 5: the batch page with Download CSV.
    await publish.click();
    await page.getByRole('link', { name: 'Download the CSV' }).first().click();
    await page.getByRole('heading', { level: 1, name: 'Payout batch' }).waitFor();
    await captureStep(page, SLUG, 5, { highlight: page.getByRole('button', { name: 'Download CSV' }) });
});
