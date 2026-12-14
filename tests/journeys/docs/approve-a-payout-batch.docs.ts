// Screenshots for docs/how-to/approve-a-payout-batch.md.
// Retake: npm run docs:screenshots -- --org <alias> --article approve-a-payout-batch
// The steps open the newest batch that is not sent yet and stop at the question, so nothing is sent.

import { test } from '../lib/fixtures.ts';
import { captureStep } from '../lib/capture.ts';

const SLUG = 'approve-a-payout-batch';
const BATCHES = '{{org}}/app/c__PW_Console#/stipends/batches';

test(`approve a payout batch @article:${SLUG}`, async ({ page, org }) => {
    // Step 1: the newest batch not sent yet, with its payouts.
    await org.open(BATCHES);
    await page.getByRole('heading', { level: 1, name: 'Payout batches' }).waitFor();
    await page.getByRole('table').getByRole('link').first().click();
    await page.getByRole('heading', { level: 1, name: 'Payout batch' }).waitFor();
    const approve = page.getByRole('button', { name: 'Approve and send' });
    await approve.waitFor();
    await captureStep(page, SLUG, 1, { highlight: page.getByRole('table').first() });

    // Step 2: send the held ones too, with a note (only when the batch has any).
    const sendHeld = page.getByRole('checkbox', { name: 'Send the held ones too' });
    if (await sendHeld.isVisible()) {
        await sendHeld.check();
        await page.getByLabel(/^Why send them\?/).fill('The board said yes on the March call');
    }
    await captureStep(page, SLUG, 2, { highlight: approve });

    // Step 3: the one question before anything is sent; the capture closes it.
    await approve.click();
    const dialog = page.getByRole('dialog');
    await dialog.waitFor();
    await captureStep(page, SLUG, 3, { highlight: dialog.getByRole('button', { name: 'Yes, send them' }) });
    await dialog.getByRole('button', { name: 'Close' }).click();
});
