// Regression script for INT-013 (API, through the Apex REST resources): Intake: the public form takes only document and picture files, and only on File questions.
// Skeleton written by tools/generators/regression from the @card:INT-013 scenarios in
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
    makeForm,
    portalSite,
    query,
    readForm,
    resetNetworkLimit,
    runId,
    sendExpectingRefusal,
    sendExpectingThanks,
    submissionFor,
    waitLikeAPerson,
    expectNoLostApplications
} from './intake.guest.ts';

const RESUME = 'Your resume';
const WHY = 'Why do you want to help?';
const HTML_PAGE = Buffer.from('<!DOCTYPE html><html><body><script>alert(1)</script></body></html>').toString('base64');
const SMALL_PDF = Buffer.from('%PDF-1.4\n1 0 obj <<>> endobj\ntrailer <<>>\n%%EOF\n').toString('base64');

test.describe('INT-013 Intake: the public form takes only document and picture files, and only on File questions', () => {
    test.beforeEach(async ({ orgApi }) => {
        await resetNetworkLimit(orgApi);
    });

    test.afterEach(async ({ orgApi }) => {
        await expectNoLostApplications(orgApi);
    });

    test(
        'The public form refuses a file that is not a document or a picture @card:INT-013',
        { tag: '@api' },
        async ({ orgApi }) => {
            // Tags: @card:INT-013 @api @guest @security
            // Given the form "Volunteer With Us" has a File question "Your resume"
            const run = runId();
            const site = await portalSite(orgApi);
            const slug = `int013-file-${run}`;
            await makeForm(orgApi, {
                name: `Volunteer With Us ${run}`,
                slug,
                questions: [{ text: RESUME, type: 'File', required: true }]
            });
            const person = { firstName: 'Ava', lastName: `Reed${run}`, email: `int013.file.${run}@example.org` };
            const form = await readForm(orgApi, site, slug);
            const resume = form.questions.find((question) => question.label === RESUME);
            expect(resume?.questionType).toBe('File');
            const withFile = (fileName: string, fileBase64: string) =>
                submissionFor(form, person, [
                    { questionId: resume?.questionId ?? '', value: null, file: { fileName, fileBase64 } }
                ]);
            const resumeFiles = async () =>
                (await query(orgApi, `SELECT Id FROM ContentVersion WHERE Title LIKE '${RESUME}%'`)).length;
            const filesBefore = await resumeFiles();
            await waitLikeAPerson(orgApi);

            // When the site guest sends "resume.pdf" whose first bytes are an HTML page
            // Then the answer is "PW_Error_Validation", and no file and no application are saved
            expect(await sendExpectingRefusal(orgApi, site, withFile('resume.pdf', HTML_PAGE))).toEqual({
                status: 400,
                labelKey: 'PW_Error_Validation'
            });
            expect(await applicationsFor(orgApi, person.email)).toHaveLength(0);
            expect(await contactsWithEmail(orgApi, person.email)).toBe(0);
            expect(await resumeFiles()).toBe(filesBefore);

            // And a real PDF named "resume.exe" is taken and saved with the title "Your resume" and the application number
            await sendExpectingThanks(orgApi, site, withFile('resume.exe', SMALL_PDF));
            const [application] = await applicationsFor(orgApi, person.email);
            expect(application).toBeTruthy();
            const files = await query<{ ContentDocument: { Title: string; FileExtension: string } }>(
                orgApi,
                `SELECT ContentDocument.Title, ContentDocument.FileExtension FROM ContentDocumentLink WHERE LinkedEntityId = '${application.Id}'`
            );
            expect(files.map((file) => file.ContentDocument)).toEqual([
                { Title: `${RESUME} ${application.Name}`, FileExtension: 'pdf' }
            ]);
        }
    );

    test('A file is taken only for a File question @card:INT-013', { tag: '@api' }, async ({ orgApi }) => {
        // Tags: @card:INT-013 @api @guest @security
        // Given the form "Volunteer With Us" has a required Long Text question "Why do you want to help?"
        const run = runId();
        const site = await portalSite(orgApi);
        const slug = `int013-text-${run}`;
        await makeForm(orgApi, {
            name: `Volunteer With Us ${run}`,
            slug,
            questions: [{ text: WHY, type: 'Long Text', required: true }]
        });
        const person = { firstName: 'Ava', lastName: `Reed${run}`, email: `int013.text.${run}@example.org` };
        const form = await readForm(orgApi, site, slug);
        const why = form.questions.find((question) => question.label === WHY);
        await waitLikeAPerson(orgApi);

        // When the site guest answers that question with a file and no text
        const submission = submissionFor(form, person, [
            { questionId: why?.questionId ?? '', value: null, file: { fileName: 'why.pdf', fileBase64: SMALL_PDF } }
        ]);

        // Then the answer is "PW_Error_Validation", and nothing is saved
        expect(await sendExpectingRefusal(orgApi, site, submission)).toEqual({
            status: 400,
            labelKey: 'PW_Error_Validation'
        });
        expect(await applicationsFor(orgApi, person.email)).toHaveLength(0);
        expect(await contactsWithEmail(orgApi, person.email)).toBe(0);
    });
    test.fixme(
        'A file sent through the real portal site is saved with its application @card:INT-013',
        { tag: '@api' },
        async () => {
            // Given the form "Volunteer With Us" has File questions "Your resume" and "A photo ID"
            // When the site guest applies with a real PDF for "Your resume" and a real JPEG for "A photo ID" through the real portal site (the site's address and its API path)
            // Then the answer is the usual thank-you
            // And one application is saved, and each File answer names the ContentDocument linked to it, titled with its question and the application number
            // And no Portwood Error Log entry with Source "PW_IntakeApplicationsService.submitApplication" was written
        }
    );
});
