// Regression script for INT-016 (API, through the Apex REST resources): Intake: the form clock comes from the server, and the spam path looks like a real one.
// Skeleton written by tools/generators/regression from the @card:INT-016 scenarios in
// score/acceptance/int.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

//
// The site guest's calls go through the portal site as the Apply page sends them; the helpers are in
// intake.guest.ts. Each test makes its own form and people under names unique to the run.

import { expect, test } from '../../lib/fixtures.ts';
import { label } from '../../lib/labels.ts';
import {
    applicationsFor,
    contactsWithEmail,
    makeForm,
    pause,
    portalSite,
    readForm,
    resetNetworkLimit,
    runId,
    sendExpectingThanks,
    setting,
    submissionFor
    expectNoLostApplications,
} from './intake.guest.ts';

const WHY = 'Why do you want to help?';

test.describe('INT-016 Intake: the form clock comes from the server, and the spam path looks like a real one', () => {
    test.beforeEach(async ({ orgApi }) => {
        await resetNetworkLimit(orgApi);
    });

    test.afterEach(async ({ orgApi }) => {
        await expectNoLostApplications(orgApi);
    });

    test(
        'A form sent with a made-up start time is treated as automated @card:INT-016',
        { tag: '@api' },
        async ({ orgApi }) => {
            // Tags: @card:INT-016 @api @guest @security
            // Given Fastest Human Form is 8 seconds (the default is 5; any value over 1 second shows it)
            const minSeconds = Number(await setting(orgApi, 'PW_Form_Min_Seconds__c'));
            expect(minSeconds).toBeGreaterThan(1);
            const run = runId();
            const site = await portalSite(orgApi);
            const slug = `int016-clock-${run}`;
            await makeForm(orgApi, {
                name: `INT-016 clock ${run}`,
                slug,
                questions: [{ text: WHY, type: 'Long Text', required: true }]
            });
            const person = { firstName: 'Ana', lastName: `Clock${run}`, email: `int016.clock.${run}@example.org` };

            // When a script reads the form with getPublicForm and sends it 1 second later with startedAt set to two minutes ago
            const form = await readForm(orgApi, site, slug);
            expect(form.formStamp, 'getPublicForm gives a stamp').toMatch(/^[a-zA-Z0-9]{15,18}\.\d+\.[0-9a-f]{64}$/);
            await pause(1_000);
            const fast = submissionFor(form, person);
            expect(fast.startedAt, 'the made-up start time is two minutes ago').toBeTruthy();

            // Then the usual thank-you comes back and nothing is saved
            await sendExpectingThanks(orgApi, site, fast);
            expect(await applicationsFor(orgApi, person.email)).toHaveLength(0);
            expect(await contactsWithEmail(orgApi, person.email)).toBe(0);

            // And the same submission with an altered formStamp, or none, saves nothing either
            await pause((minSeconds + 1) * 1_000);
            const stamp = form.formStamp ?? '';
            const altered = stamp.slice(0, -1) + (stamp.endsWith('0') ? '1' : '0');
            await sendExpectingThanks(orgApi, site, { ...fast, formStamp: altered });
            await sendExpectingThanks(orgApi, site, { ...fast, formStamp: null });
            expect(await applicationsFor(orgApi, person.email)).toHaveLength(0);
            expect(await contactsWithEmail(orgApi, person.email)).toBe(0);

            // (and the same stamp, unaltered, now saves: the form itself is fine)
            await sendExpectingThanks(orgApi, site, fast);
            expect(await applicationsFor(orgApi, person.email)).toHaveLength(1);
        }
    );

    test(
        'The Apply page sends back the stamp it was given @card:INT-016',
        { tag: '@api' },
        async ({ orgApi, page }) => {
            // Tags: @card:INT-016 @api @guest
            // Given a visitor opens the Apply page for "Volunteer With Us"
            const run = runId();
            const site = await portalSite(orgApi);
            const slug = `int016-page-${run}`;
            await makeForm(orgApi, {
                name: `Volunteer With Us ${run}`,
                slug,
                questions: [{ text: WHY, type: 'Long Text', required: true }]
            });
            const email = `int016.page.${run}@example.org`;
            const formRead = page.waitForResponse((response) => response.url().endsWith('/intake/getPublicForm'));
            await page.goto(`${site}/#/apply/${slug}`);
            const given = (await (await formRead).json()) as { formStamp: string };
            expect(given.formStamp).toBeTruthy();

            // When they answer every question and press Send after 30 seconds
            const field = (text: string) =>
                page.getByRole('textbox', { name: new RegExp(`^${text.replace(/[?.]/g, '\\$&')}`) });
            await field(label('apply.firstName')).fill('Ana');
            await field(label('apply.lastName')).fill(`Page${run}`);
            await field(label('apply.email')).fill(email);
            await field(WHY).fill('I like to help');
            await page.waitForTimeout(30_000);
            const sent = page.waitForRequest((request) => request.url().endsWith('/intake/submitApplication'));
            await page.getByRole('button', { name: label('apply.send') }).click();

            // Then the application is saved, timed from the stamp getPublicForm gave the page
            const body = (await sent).postDataJSON() as { submission: { formStamp: string } };
            expect(body.submission.formStamp).toBe(given.formStamp);
            await expect(page.getByRole('status').getByText(label('apply.thanks.title'))).toBeVisible();
            expect(await applicationsFor(orgApi, email)).toHaveLength(1);
        }
    );
});
