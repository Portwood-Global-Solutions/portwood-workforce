// Screenshots for docs/how-to/connect-a-background-check-or-payment-provider.md.
// Retake: npm run docs:screenshots -- --org <alias> --article connect-a-background-check-or-payment-provider
// The wizard is walked twice: a Flow for background checks (steps 2 to 4 and 6),
// then donations for the Give link (step 5). Nothing is published.

import type { Page } from '@playwright/test';
import { test } from '../lib/fixtures.ts';
import { captureStep } from '../lib/capture.ts';

const SLUG = 'connect-a-background-check-or-payment-provider';
const LIST = '{{org}}/app/c__PW_Console#/provider-slots';
const SETUP = '{{org}}/app/c__PW_Console#/provider-slots/setup';

async function stepReady(page: Page, stepId: string): Promise<void> {
    await page.locator(`form[data-pw-wizard-step="${stepId}"][data-pw-state="ready"]`).waitFor();
}

async function next(page: Page): Promise<void> {
    await page.getByRole('button', { name: 'Next', exact: true }).click();
}

test(`connect a background check or payment provider @article:${SLUG}`, async ({ page, org }) => {
    // Step 1: the list of slots.
    await org.open(LIST);
    await page.getByRole('heading', { level: 1, name: 'Providers' }).waitFor();
    await captureStep(page, SLUG, 1, { highlight: page.getByRole('link', { name: 'Add a provider' }).first() });

    // Step 2: which slot.
    await org.open(`${SETUP}?slot=Background%20Check`);
    await stepReady(page, 'slot');
    await captureStep(page, SLUG, 2);

    // Step 3: who does the work.
    await next(page);
    await stepReady(page, 'kind');
    await page.getByRole('radio', { name: /^Flow/ }).check();
    await captureStep(page, SLUG, 3);

    // Step 4: the Flow's name.
    await next(page);
    await stepReady(page, 'name');
    await page.getByRole('textbox', { name: /API name/ }).fill('Demo_Background_Check_Adapter');
    await captureStep(page, SLUG, 4);

    // Step 6: the check step, with Publish outlined (not pressed).
    await next(page);
    await page.getByRole('button', { name: 'Publish', exact: true }).waitFor();
    await captureStep(page, SLUG, 6, { highlight: page.getByRole('button', { name: 'Publish', exact: true }) });

    // Step 5: the Give link, on the donations slot.
    await org.open(`${SETUP}?slot=Donation`);
    await stepReady(page, 'slot');
    await next(page);
    await stepReady(page, 'kind');
    await page.getByRole('radio', { name: /^Manual/ }).check();
    await next(page);
    await stepReady(page, 'giveUrl');
    await page.getByRole('textbox', { name: /Web address/ }).fill('https://give.example.org/spring');
    await captureStep(page, SLUG, 5);

    // Step 7: a test request sent through the first ready slot.
    await org.open(LIST);
    const send = page.getByRole('button', { name: /^Send a test/ }).first();
    await send.click();
    await page.getByRole('status').filter({ hasText: 'The test request went to' }).waitFor();
    await captureStep(page, SLUG, 7);
});
