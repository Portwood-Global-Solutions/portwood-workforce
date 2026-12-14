// Screenshots for docs/how-to/add-members-from-a-group-record.md.
// Retake: npm run docs:screenshots -- --org <alias> --article add-members-from-a-group-record
// The org needs the Portwood Group Members card on the Group and Account record pages, the
// sample data (a group and contacts), and a Corporate Partner account. Step 3 presses Save, so it
// adds one sample contact to the first group; a rerun adds no one twice.

import { test } from '../lib/fixtures.ts';
import { captureStep } from '../lib/capture.ts';

const SLUG = 'add-members-from-a-group-record';

test(`add members from a group record @article:${SLUG}`, async ({ page, org }) => {
    const card = page.locator('c-pw-group-members');

    await org.open('{{org}}/lightning/o/PW_Volunteer_Group__c/list');
    await page.getByRole('grid').getByRole('link').first().click();
    await card.getByRole('combobox', { name: 'Person' }).waitFor();
    await captureStep(page, SLUG, 1, { highlight: card });

    await card.getByRole('combobox', { name: 'Person' }).fill('an');
    await page.getByRole('option').first().click();
    const addToList = card.getByRole('button', { name: 'Add to list' });
    await addToList.click();
    await card.getByRole('heading', { name: /^Ready to add/ }).waitFor();
    await captureStep(page, SLUG, 2, { highlight: card.getByRole('button', { name: /^Save / }) });

    await card.getByRole('button', { name: /^Save / }).click();
    await card.getByRole('table').waitFor();
    await captureStep(page, SLUG, 3, { highlight: card.getByRole('table') });

    await org.open('{{org}}/lightning/o/Account/list');
    await page.getByRole('grid').getByRole('link').first().click();
    const partnerReport = card.getByRole('button', { name: 'Partner report' });
    await partnerReport.click();
    await card.getByRole('status').or(card.locator('dl')).first().waitFor();
    await captureStep(page, SLUG, 4, { highlight: card });
});
