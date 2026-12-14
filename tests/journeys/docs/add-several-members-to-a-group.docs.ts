// Screenshots for docs/how-to/add-several-members-to-a-group.md.
// Retake: npm run docs:screenshots -- --org <alias> --article add-several-members-to-a-group
// The org needs the Portwood Group Members card on the Group record page and the sample data. The
// run adds Ben Novak to Acme Logistics Team through the card, then takes him out again, so the
// group ends as it began.

import { test } from '../lib/fixtures.ts';
import { captureStep } from '../lib/capture.ts';
import { orgRequestContext } from '../lib/org-auth.ts';

const SLUG = 'add-several-members-to-a-group';
const PERSON = 'Ben Novak';
// The seed creates its records with one timestamp, so pick the group by name.
const SAMPLE_GROUP = "SELECT Id FROM PW_Volunteer_Group__c WHERE Name = 'Acme Logistics Team' LIMIT 1";

test(`add several members to a group @article:${SLUG}`, async ({ page, org, playwright }) => {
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
    const takeOut = async (): Promise<void> => {
        await row.getByRole('button', { name: 'Take out' }).click();
        await card.getByRole('alertdialog').getByRole('button', { name: 'Yes, take them out' }).click();
        await row.waitFor({ state: 'detached' });
    };
    // A rerun starts from the same group.
    if ((await row.count()) > 0) {
        await takeOut();
    }
    const personBox = card.getByRole('combobox', { name: 'Person' });
    await captureStep(page, SLUG, 1, { highlight: card.locator('p').first() });

    // The record picker searches only on real key presses, from the third letter on.
    await personBox.click();
    await personBox.pressSequentially('Ben', { delay: 100 });
    const match = page.getByRole('option', { name: new RegExp(PERSON) }).first();
    await match.waitFor();
    await match.click();
    await card.getByRole('button', { name: 'Add to list' }).click();
    const save = card.getByRole('button', { name: /^Save / });
    await card.getByRole('heading', { name: /^Ready to add/ }).waitFor();
    await captureStep(page, SLUG, 2, { highlight: save });

    await save.click();
    await row.waitFor();
    await card.getByRole('heading', { name: /^Ready to add/ }).waitFor({ state: 'detached' });
    await personBox.blur();
    await captureStep(page, SLUG, 3, { highlight: personBox });

    await takeOut();
});
