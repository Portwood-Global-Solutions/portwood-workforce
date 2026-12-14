// Screenshots for docs/how-to/take-members-out-of-a-group.md.
// Retake: npm run docs:screenshots -- --org <alias> --article take-members-out-of-a-group
// The org needs the Portwood Group Members card on the Group record page and the sample data. The
// run adds Ana Young to Acme Logistics Team through the card if she is not in it, then takes her
// out, so the group ends as it began.

import { test } from '../lib/fixtures.ts';
import { captureStep } from '../lib/capture.ts';
import { orgRequestContext } from '../lib/org-auth.ts';

const SLUG = 'take-members-out-of-a-group';
const PERSON = 'Ana Young';
// The seed creates its records with one timestamp, so pick the group by name.
const SAMPLE_GROUP = "SELECT Id FROM PW_Volunteer_Group__c WHERE Name = 'Acme Logistics Team' LIMIT 1";

test(`take members out of a group @article:${SLUG}`, async ({ page, org, playwright }) => {
    const card = page.locator('c-pw-group-members');

    // Volunteer Group has no list views, so open the record by its Id.
    const api = await orgRequestContext(playwright.request);
    const answer = await api.request.get(
        `/services/data/v${api.apiVersion}/query?q=${encodeURIComponent(SAMPLE_GROUP)}`
    );
    const groupId = ((await answer.json()) as { records?: { Id: string }[] }).records?.[0]?.Id;
    await api.dispose();
    if (!answer.ok() || !groupId) {
        throw new Error('The org has no Acme Logistics Team group; load the sample data first.');
    }

    await org.open(`{{org}}/lightning/r/PW_Volunteer_Group__c/${groupId}/view`);
    const table = card.getByRole('table');
    await table.waitFor();
    const row = table.getByRole('row').filter({ has: page.getByRole('rowheader', { name: PERSON }) });

    // Someone to take out: add Ana Young through the card first. The record picker searches only on
    // real key presses, from the third letter on.
    if ((await row.count()) === 0) {
        const personBox = card.getByRole('combobox', { name: 'Person' });
        await personBox.click();
        await personBox.pressSequentially('Ana', { delay: 100 });
        const match = page.getByRole('option', { name: new RegExp(PERSON) }).first();
        await match.waitFor();
        await match.click();
        await card.getByRole('button', { name: 'Add to list' }).click();
        await card.getByRole('button', { name: /^Save / }).click();
        await row.waitFor();
    }
    const takeOut = row.getByRole('button', { name: 'Take out' });
    await captureStep(page, SLUG, 1, { highlight: takeOut });

    await takeOut.click();
    const confirm = card.getByRole('alertdialog');
    await confirm.waitFor();
    await captureStep(page, SLUG, 2, { highlight: confirm.getByRole('button', { name: 'Yes, take them out' }) });

    await confirm.getByRole('button', { name: 'Yes, take them out' }).click();
    await card.getByRole('status').filter({ hasText: 'is out of the group' }).waitFor();
    await row.waitFor({ state: 'detached' });
    await captureStep(page, SLUG, 3, { highlight: table });
});
