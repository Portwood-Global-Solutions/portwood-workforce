// Regression script for INT-015 (API, through the Apex REST resources): Intake: rate limits a stranger can't burn for someone else, and one per person whatever the plus sign.
// Skeleton written by tools/generators/regression from the @card:INT-015 scenarios in
// score/acceptance/int.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

//
// The site guest's calls go through the portal site as the Apply page sends them; the helpers are in
// intake.guest.ts. Each test makes its own forms and emails, unique to the run, so the per-email
// counts start at zero; the network count is reset before each test.

import { expect, test } from '../../lib/fixtures.ts';
import {
    applicationsFor,
    makeForm,
    portalSite,
    readForm,
    resetNetworkLimit,
    runId,
    send,
    sendExpectingRefusal,
    sendExpectingThanks,
    setting,
    submissionFor,
    waitLikeAPerson,
    expectNoLostApplications
} from './intake.guest.ts';

const WHY = 'Why do you want to help?';

test.describe("INT-015 Intake: rate limits a stranger can't burn for someone else, and one per person whatever the plus sign", () => {
    test.beforeEach(async ({ orgApi }) => {
        await resetNetworkLimit(orgApi);
    });

    test.afterEach(async ({ orgApi }) => {
        await expectNoLostApplications(orgApi);
    });

    test(
        "Sending someone's email to a closed form does not use up their applications @card:INT-015",
        { tag: '@api' },
        async ({ orgApi }) => {
            // Tags: @card:INT-015 @api @guest @security
            // Given Applications per Email per Day is 3
            expect(Number(await setting(orgApi, 'PW_Applications_Per_Day__c'))).toBe(3);
            const run = runId();
            const site = await portalSite(orgApi);
            const open = `int015-open-${run}`;
            const closed = `int015-closed-${run}`;
            const questions = [{ text: WHY, type: 'Long Text' as const, required: true }];
            await makeForm(orgApi, { name: `Volunteer With Us ${run}`, slug: open, questions });
            await makeForm(orgApi, { name: `Closed ${run}`, slug: closed, questions, active: false });
            const ava = { firstName: 'Ava', lastName: `Reed${run}`, email: `ava.reed.${run}@example.org` };

            // When a stranger sends "ava.reed@example.org" to a closed form 5 times
            const form = await readForm(orgApi, site, open);
            for (let time = 0; time < 5; time += 1) {
                const response = await send(orgApi, site, { ...submissionFor(form, ava), formSlug: closed });
                expect(response.status(), 'a closed form takes nothing').toBe(400);
                expect(((await response.json()) as { labelKey: string }).labelKey).toBe('PW_Error_Int_Form_Closed');
            }

            // Then Ava can still send 3 applications to "Volunteer With Us" today
            await waitLikeAPerson(orgApi);
            for (let time = 0; time < 3; time += 1) {
                await sendExpectingThanks(orgApi, site, submissionFor(form, ava));
            }
            expect(await applicationsFor(orgApi, ava.email)).toHaveLength(3);
        }
    );

    test(
        'Plus-addressing does not get around the per-email limit @card:INT-015',
        { tag: '@api' },
        async ({ orgApi }) => {
            // Tags: @card:INT-015 @api @guest @security
            // Given Applications per Email per Day is 3
            expect(Number(await setting(orgApi, 'PW_Applications_Per_Day__c'))).toBe(3);
            const run = runId();
            const site = await portalSite(orgApi);
            const slug = `int015-plus-${run}`;
            await makeForm(orgApi, {
                name: `Volunteer With Us ${run}`,
                slug,
                questions: [{ text: WHY, type: 'Long Text', required: true }]
            });
            const form = await readForm(orgApi, site, slug);
            const as = (email: string) => submissionFor(form, { firstName: 'Ava', lastName: `Reed${run}`, email });
            await waitLikeAPerson(orgApi);

            // When the site guest applies as "ava+1@example.org", "AVA+2@Example.org", and "ava@example.org"
            await sendExpectingThanks(orgApi, site, as(`ava${run}+1@example.org`));
            await sendExpectingThanks(orgApi, site, as(`AVA${run.toUpperCase()}+2@Example.org`));
            await sendExpectingThanks(orgApi, site, as(`ava${run}@example.org`));

            // Then a fourth application as "ava+4@example.org" is refused with "PW_Error_Rate_Limited"
            expect(await sendExpectingRefusal(orgApi, site, as(`ava${run}+4@example.org`))).toEqual({
                status: 429,
                labelKey: 'PW_Error_Rate_Limited'
            });
            expect(await applicationsFor(orgApi, `ava${run}+4@example.org`)).toHaveLength(0);
        }
    );

    test(
        'A second application while one is waiting is flagged for a coordinator @card:INT-015',
        { tag: '@api' },
        async ({ orgApi }) => {
            // Tags: @card:INT-015 @api @guest
            // Given "Ava Reed" has a Submitted application on "Volunteer With Us"
            const run = runId();
            const site = await portalSite(orgApi);
            const slug = `int015-again-${run}`;
            await makeForm(orgApi, {
                name: `Volunteer With Us ${run}`,
                slug,
                questions: [{ text: WHY, type: 'Long Text', required: true }]
            });
            const ava = { firstName: 'Ava', lastName: `Reed${run}`, email: `ava.reed.${run}@example.org` };
            const form = await readForm(orgApi, site, slug);
            await waitLikeAPerson(orgApi);
            await sendExpectingThanks(orgApi, site, submissionFor(form, ava));
            const [first] = await applicationsFor(orgApi, ava.email);
            expect(first.PW_Status__c).toBe('Submitted');
            expect(first.PW_Possible_Duplicate__c).toBe(false);

            // When the site guest applies again as Ava on the same form
            // Then the usual thank-you comes back, and the new application is linked to Ava with Possible Duplicate checked
            await sendExpectingThanks(orgApi, site, submissionFor(form, ava));
            const both = await applicationsFor(orgApi, ava.email);
            expect(both).toHaveLength(2);
            const second = both.find((application) => application.Id !== first.Id);
            expect(second?.PW_Contact__c).toBe(first.PW_Contact__c);
            expect(second?.PW_Possible_Duplicate__c).toBe(true);
        }
    );
});
