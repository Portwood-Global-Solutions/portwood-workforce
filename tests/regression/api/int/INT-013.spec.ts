// Regression script for INT-013 (API, through the Apex REST resources): Intake: the public form takes only document and picture files, and only on File questions.
// Skeleton written by tools/generators/regression from the @card:INT-013 scenarios in
// score/acceptance/int.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('INT-013 Intake: the public form takes only document and picture files, and only on File questions', () => {
    test.fixme(
        'The public form refuses a file that is not a document or a picture @card:INT-013',
        { tag: '@api' },
        async () => {
            // Tags: @card:INT-013 @api @guest @security
            // Given the form "Volunteer With Us" has a File question "Your resume"
            // When the site guest sends "resume.pdf" whose first bytes are an HTML page
            // Then the answer is "PW_Error_Validation", and no file and no application are saved
            // And a real PDF named "resume.exe" is taken and saved with the title "Your resume" and the application number
        }
    );

    test.fixme('A file is taken only for a File question @card:INT-013', { tag: '@api' }, async () => {
        // Tags: @card:INT-013 @api @guest @security
        // Given the form "Volunteer With Us" has a required Long Text question "Why do you want to help?"
        // When the site guest answers that question with a file and no text
        // Then the answer is "PW_Error_Validation", and nothing is saved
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
    test.fixme(
        'A question mapped to a field answers may not fill costs known and new emails the same work @card:INT-013',
        { tag: '@api' },
        async () => {
            // Given the form "Volunteer With Us" has a Text question "Notes" mapped to a Contact field answers may not fill
            // And a Contact "Ava Reed" with email "ava.reed@example.org"
            // When the site guest applies once as Ava and once as "New Person" with email "new.person@example.org", with the same answers
            // Then both answers are the usual thank-you
            // And both requests make the same queries, DML statements, and DML rows
            // And each request logged one WARNING entry for the "Notes" question, and neither copied its answer to a Contact
        }
    );
});
