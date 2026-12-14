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
const PHOTO = 'A photo ID';
const WHY = 'Why do you want to help?';
const HTML_PAGE = Buffer.from('<!DOCTYPE html><html><body><script>alert(1)</script></body></html>').toString('base64');
// The first bytes of a JPEG (FF D8 FF E0 and the JFIF header), then its end marker.
const SMALL_JPEG = Buffer.from([
    0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10, 0x4a, 0x46, 0x49, 0x46, 0x00, 0x01, 0x01, 0x00, 0x00, 0x01, 0x00, 0x01, 0x00,
    0x00, 0xff, 0xd9
]).toString('base64');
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
            expect(
                files.map((file) => ({
                    Title: file.ContentDocument.Title,
                    FileExtension: file.ContentDocument.FileExtension
                }))
            ).toEqual([{ Title: `${RESUME} ${application.Name}`, FileExtension: 'pdf' }]);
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
    test(
        'A file sent through the real portal site is saved with its application @card:INT-013',
        { tag: '@api' },
        async ({ orgApi }) => {
            // Tags: @card:INT-013 @api @op:Intake.submitApplication @public @security
            // Given the form "Volunteer With Us" has File questions "Your resume" and "A photo ID"
            const run = runId();
            const site = await portalSite(orgApi);
            const slug = `int013-site-${run}`;
            await makeForm(orgApi, {
                name: `Volunteer With Us ${run}`,
                slug,
                questions: [
                    { text: RESUME, type: 'File', required: true },
                    { text: PHOTO, type: 'File', required: true }
                ]
            });
            const person = { firstName: 'Ava', lastName: `Reed${run}`, email: `int013.site.${run}@example.org` };
            const form = await readForm(orgApi, site, slug);
            const idOf = (text: string) => form.questions.find((question) => question.label === text)?.questionId ?? '';
            await waitLikeAPerson(orgApi);

            // When the site guest applies with a real PDF for "Your resume" and a real JPEG for "A photo ID"
            // through the real portal site (the site's address and its API path)
            await sendExpectingThanks(
                orgApi,
                site,
                submissionFor(form, person, [
                    { questionId: idOf(RESUME), value: null, file: { fileName: 'resume.pdf', fileBase64: SMALL_PDF } },
                    { questionId: idOf(PHOTO), value: null, file: { fileName: 'id.jpg', fileBase64: SMALL_JPEG } }
                ])
            );

            // Then the answer is the usual thank-you (above)
            // And one application is saved, and each File answer names the ContentDocument linked to it,
            // titled with its question and the application number
            const applications = await applicationsFor(orgApi, person.email);
            expect(applications).toHaveLength(1);
            const [application] = applications;
            const answers = await query<{ PW_Question_Text__c: string; PW_File_Id__c: string }>(
                orgApi,
                'SELECT PW_Question_Text__c, PW_File_Id__c FROM PW_Application_Answer__c ' +
                    `WHERE PW_Application__c = '${application.Id}' AND PW_File_Id__c != null ORDER BY PW_Question_Text__c`
            );
            const links = await query<{ ContentDocumentId: string; ContentDocument: { Title: string } }>(
                orgApi,
                `SELECT ContentDocumentId, ContentDocument.Title FROM ContentDocumentLink WHERE LinkedEntityId = '${application.Id}'`
            );
            const titleOf = new Map(links.map((link) => [link.ContentDocumentId, link.ContentDocument.Title]));
            expect(answers.map((answer) => [answer.PW_Question_Text__c, titleOf.get(answer.PW_File_Id__c)])).toEqual([
                [PHOTO, `${PHOTO} ${application.Name}`],
                [RESUME, `${RESUME} ${application.Name}`]
            ]);

            // And no Portwood Error Log entry with Source "PW_IntakeApplicationsService.submitApplication"
            // was written (the afterEach check, made here too so this scenario says it)
            await expectNoLostApplications(orgApi);
        }
    );
});
