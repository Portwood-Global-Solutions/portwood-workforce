// Screenshots for docs/how-to/add-members-from-a-group-record.md.
// Retake: npm run docs:screenshots -- --org <alias> --article add-members-from-a-group-record
// The org needs the Portwood Group Members card on the Group and Account record pages, the
// sample data (a group and contacts), and a Corporate Partner account. Step 3 presses Save, so it
// adds one sample contact to Acme Logistics Team; a rerun adds no one twice.

import { test } from '../lib/fixtures.ts';
import { captureStep } from '../lib/capture.ts';
import { orgRequestContext } from '../lib/org-auth.ts';

const SLUG = 'add-members-from-a-group-record';
// The seed creates its records with one timestamp, so pick them by name for the same record each run.
const SAMPLE_GROUP = "SELECT Id FROM PW_Volunteer_Group__c WHERE Name = 'Acme Logistics Team' LIMIT 1";
const SAMPLE_PARTNER =
    "SELECT Id FROM Account WHERE Name = 'Kestrel Printing' AND PW_Is_Corporate_Partner__c = true LIMIT 1";

test(`add members from a group record @article:${SLUG}`, async ({ page, org, playwright }) => {
    const card = page.locator('c-pw-group-members');

    // Volunteer Group has no list views and a new org has no recent records, so open each record by
    // its Id rather than clicking a list row.
    const api = await orgRequestContext(playwright.request);
    const firstId = async (soql: string, what: string): Promise<string> => {
        const answer = await api.request.get(`/services/data/v${api.apiVersion}/query?q=${encodeURIComponent(soql)}`);
        const body = (await answer.json()) as { records?: { Id: string }[] };
        const id = body.records?.[0]?.Id;
        if (!answer.ok() || !id) {
            throw new Error(`The org has no ${what}; load the sample data first.`);
        }
        return id;
    };
    const groupId = await firstId(SAMPLE_GROUP, 'Acme Logistics Team group');
    const partnerId = await firstId(SAMPLE_PARTNER, 'Kestrel Printing partner account');
    await api.dispose();

    await org.open(`{{org}}/lightning/r/PW_Volunteer_Group__c/${groupId}/view`);
    await card.getByRole('combobox', { name: 'Person' }).waitFor();
    await captureStep(page, SLUG, 1, { highlight: card });

    // lightning-record-picker searches from the third letter on, and only on real key presses (fill
    // sets the value without them), so type three letters and wait for the results.
    const personBox = card.getByRole('combobox', { name: 'Person' });
    await personBox.click();
    await personBox.pressSequentially('Ana', { delay: 100 });
    const firstMatch = page.getByRole('option').first();
    await firstMatch.waitFor();
    await firstMatch.click();
    const addToList = card.getByRole('button', { name: 'Add to list' });
    await addToList.click();
    await card.getByRole('heading', { name: /^Ready to add/ }).waitFor();
    await captureStep(page, SLUG, 2, { highlight: card.getByRole('button', { name: /^Save / }) });

    await card.getByRole('button', { name: /^Save / }).click();
    await card.getByRole('table').waitFor();
    await captureStep(page, SLUG, 3, { highlight: card.getByRole('table') });

    await org.open(`{{org}}/lightning/r/Account/${partnerId}/view`);
    const partnerReport = card.getByRole('button', { name: 'Partner report' });
    await partnerReport.click();
    await card.getByRole('status').or(card.locator('dl')).first().waitFor();
    await captureStep(page, SLUG, 4, { highlight: card });
});
