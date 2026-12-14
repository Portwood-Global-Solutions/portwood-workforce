// Screenshots for docs/how-to/plan-a-company-team-day.md.
// Retake: npm run docs:screenshots -- --org <alias> --article plan-a-company-team-day
// The org needs the sample data: at least one team day request to plan and one running
// program with a role. The steps stop at the review step, so nothing is published.

import { test } from '../lib/fixtures.ts';
import { captureStep } from '../lib/capture.ts';

const SLUG = 'plan-a-company-team-day';

test(`plan a company team day @article:${SLUG}`, async ({ page, org }) => {
    const next = page.getByRole('button', { name: 'Next', exact: true });
    const step = (id: string) => page.locator(`form[data-pw-wizard-step="${id}"][data-pw-state="ready"]`);

    await org.open('{{org}}/app/c__PW_Console#/groups/team-days');
    await page.getByRole('heading', { level: 1, name: 'Team days' }).waitFor();
    const makeShift = page.getByRole('link', { name: /^Make shift for / }).first();
    await captureStep(page, SLUG, 1, { highlight: makeShift });

    await makeShift.click();
    await step('program').waitFor();
    await captureStep(page, SLUG, 2, { highlight: next });

    await next.click();
    await step('role').waitFor();
    await next.click();
    await step('when').waitFor();
    await captureStep(page, SLUG, 3, { highlight: next });

    await next.click();
    await step('spots').waitFor();
    await captureStep(page, SLUG, 4, { highlight: next });

    await next.click();
    await step('eventName').waitFor();
    await next.click();
    await step('review').waitFor();
    await captureStep(page, SLUG, 5, {
        highlight: page.getByRole('button', { name: 'Publish', exact: true })
    });

    await org.open('{{org}}/app/c__PW_Console#/groups/partner-report');
    await page.getByRole('heading', { level: 1, name: 'Partner report' }).waitFor();
    await captureStep(page, SLUG, 6, { mask: [page.getByRole('table')] });
});
