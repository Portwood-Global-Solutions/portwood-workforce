// Regression script for INT-012 (API, through the Apex REST resources): Intake: public applications get past the org's duplicate rules, and the email match comes first.
// Skeleton written by tools/generators/regression from the @card:INT-012 scenarios in
// score/acceptance/int.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

//
// The site guest's calls go through the portal site as the Apply page sends them; the helpers are in
// intake.guest.ts. Each test makes its own form and people under names unique to the run.

import { expect, test } from '../../lib/fixtures.ts';
import {
    applicationsFor,
    contactsWithEmail,
    deleteMany,
    insert,
    insertMany,
    makeForm,
    portalSite,
    query,
    readForm,
    resetNetworkLimit,
    runId,
    sendExpectingThanks,
    submissionFor,
    waitLikeAPerson,
    expectNoLostApplications
} from './intake.guest.ts';

const WHY = 'Why do you want to help?';

test.describe("INT-012 Intake: public applications get past the org's duplicate rules, and the email match comes first", () => {
    test.beforeEach(async ({ orgApi }) => {
        await resetNetworkLimit(orgApi);
    });

    test.afterEach(async ({ orgApi }) => {
        await expectNoLostApplications(orgApi);
    });

    test(
        "A near match under the org's duplicate rules still saves the application @card:INT-012",
        { tag: '@api' },
        async ({ orgApi }) => {
            // Tags: @card:INT-012 @api @guest @security
            // Given the org has an active Alert duplicate rule on Contact matching name and phone
            // (a scratch org's Standard Contact Duplicate Rule: Allow with an alert, and its matching
            // rule matches first name, last name, and phone)
            const rules = await query<{ DeveloperName: string }>(
                orgApi,
                "SELECT DeveloperName FROM DuplicateRule WHERE SobjectType = 'Contact' AND IsActive = true"
            );
            expect(rules.length, 'an active duplicate rule on Contact').toBeGreaterThan(0);
            const run = runId();
            const site = await portalSite(orgApi);
            const slug = `int012-alert-${run}`;
            await makeForm(orgApi, {
                name: `Volunteer With Us ${run}`,
                slug,
                questions: [{ text: WHY, type: 'Long Text', required: true }]
            });

            // And a Contact "Ava Reed" with phone "555-0100" and email "ava.reed@example.org"
            const phone = '555-0100';
            await insert(orgApi, 'Contact', {
                FirstName: 'Ava',
                LastName: `Reed${run}`,
                Phone: phone,
                Email: `ava.reed.${run}@example.org`
            });

            // When the site guest applies on the Apply page as "Ava Reed", email "ava.r@example.org", phone "555-0100"
            const typed = `ava.r.${run}@example.org`;
            const form = await readForm(orgApi, site, slug);
            await waitLikeAPerson(orgApi);

            // Then the usual thank-you comes back
            await sendExpectingThanks(
                orgApi,
                site,
                submissionFor(form, { firstName: 'Ava', lastName: `Reed${run}`, email: typed, phone })
            );

            // And a new Contact is saved, and the application has Possible Duplicate checked and Matched an Existing Person unchecked
            expect(await contactsWithEmail(orgApi, typed)).toBe(1);
            const [application] = await applicationsFor(orgApi, typed);
            expect(application?.PW_Possible_Duplicate__c).toBe(true);
            expect(application?.PW_Matched_Existing__c).toBe(false);
        }
    );

    test.fixme(
        'A Block duplicate rule links the application to the matched person and leaves it for a coordinator @card:INT-012',
        { tag: '@api' },
        async () => {
            // Tags: @card:INT-012 @api @guest @security
            // Not built: it needs a Block duplicate rule on Contact, which is org setup (a DuplicateRule and
            // MatchingRule deploy) that would change every other script's run. PW_IntakeDuplicateRulesTest
            // covers the Block path in Apex.
            // Given the org's duplicate rule on Contact blocks a name and phone match
            // And a Contact "Ava Reed" with phone "555-0100" and email "ava.reed@example.org"
            // And the form "Volunteer With Us" has Auto-Approve checked
            // When the site guest applies as "Ava Reed", email "ava.r@example.org", phone "555-0100"
            // Then the usual thank-you comes back, with no error and no 500
            // And the application is linked to the existing "Ava Reed" with Possible Duplicate checked, and her Contact is unchanged
            // And the application stays Submitted, and no welcome email is sent
        }
    );

    test('The email match is found whatever the namesakes @card:INT-012', { tag: '@api' }, async ({ orgApi }) => {
        // Tags: @card:INT-012 @api @guest
        // Given 1,000 Contacts named Reed and an older Contact "Ava Reed" with email "ava.reed@example.org"
        const run = runId();
        const site = await portalSite(orgApi);
        const slug = `int012-email-${run}`;
        await makeForm(orgApi, {
            name: `Volunteer With Us ${run}`,
            slug,
            questions: [{ text: WHY, type: 'Long Text', required: true }]
        });
        const email = `ava.reed.${run}@example.org`;
        const avaId = await insert(orgApi, 'Contact', { FirstName: 'Ava', LastName: `Reed${run}`, Email: email });
        const namesakes = await insertMany(
            orgApi,
            'Contact',
            Array.from({ length: 1000 }, (_, index) => ({
                FirstName: 'Ava',
                LastName: `Reed${run}`,
                Description: `namesake ${index}`
            }))
        );
        try {
            // When the site guest applies as "Ava Reed" with email "ava.reed@example.org"
            const form = await readForm(orgApi, site, slug);
            await waitLikeAPerson(orgApi);
            await sendExpectingThanks(
                orgApi,
                site,
                submissionFor(form, { firstName: 'Ava', lastName: `Reed${run}`, email })
            );

            // Then the application is linked to that Contact, no second Contact is made, and Matched an Existing Person is checked
            const [application] = await applicationsFor(orgApi, email);
            expect(application?.PW_Contact__c).toBe(avaId);
            expect(await contactsWithEmail(orgApi, email)).toBe(1);
            expect(application?.PW_Matched_Existing__c).toBe(true);
        } finally {
            await deleteMany(orgApi, namesakes);
        }
    });
});
