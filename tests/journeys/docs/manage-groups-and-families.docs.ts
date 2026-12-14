// Screenshots for docs/how-to/manage-groups-and-families.md.
// Retake: npm run docs:screenshots -- --org <alias> --article manage-groups-and-families
// The org needs the sample data: at least one group and contacts to find by name. The steps stop
// at the check step, so nothing is published; step 5 opens the first group in the list.

import { test } from '../lib/fixtures.ts';
import { captureStep } from '../lib/capture.ts';

const SLUG = 'manage-groups-and-families';

test(`manage groups and families @article:${SLUG}`, async ({ page, org }) => {
    const next = page.getByRole('button', { name: 'Next', exact: true });
    const step = (id: string) => page.locator(`form[data-pw-wizard-step="${id}"][data-pw-state="ready"]`);

    await org.open('{{org}}/app/c__PW_Console#/groups');
    await page.getByRole('heading', { level: 1, name: 'Groups' }).waitFor();
    const newGroup = page.getByRole('link', { name: 'New group' }).first();
    await captureStep(page, SLUG, 1, { highlight: newGroup });

    await newGroup.click();
    await step('details').waitFor();
    await page.getByLabel('Group name').fill('Rivera Family');
    await captureStep(page, SLUG, 2, { highlight: next });

    await next.click();
    await step('members').waitFor();
    await page.getByLabel('Name or email').fill('an');
    await page.getByRole('button', { name: 'Search', exact: true }).click();
    await page.getByRole('radio').nth(2).click();
    await page.getByLabel('Part in the group').selectOption('Leader');
    await page.getByRole('button', { name: 'Add person', exact: true }).click();
    await captureStep(page, SLUG, 3, { highlight: next });

    await next.click();
    await step('review').waitFor();
    await captureStep(page, SLUG, 4, {
        highlight: page.getByRole('button', { name: 'Publish', exact: true })
    });

    await org.open('{{org}}/app/c__PW_Console#/groups');
    await page
        .getByRole('link', { name: /^Open / })
        .first()
        .click();
    await page.getByRole('heading', { name: 'Add a person' }).waitFor();
    await captureStep(page, SLUG, 5);
});
