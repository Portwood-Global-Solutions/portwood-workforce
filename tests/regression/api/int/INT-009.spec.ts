// Regression script for INT-009 (API, through the Apex REST resources): Intake service: approve applications on Auto-Approve forms.
// Skeleton written by tools/generators/regression from the @card:INT-009 scenarios in
// score/acceptance/int.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('INT-009 Intake service: approve applications on Auto-Approve forms', () => {
    test.fixme(
        'An application on an Auto-Approve form is approved without review @card:INT-009',
        { tag: '@api' },
        async () => {
            // Tags: @card:INT-009 @api @op:Intake.autoApproveApplications @system
            // Given a published form "Event day helpers" with Auto-Approve checked, for a program with a screening plan
            // When a new person "Ana Ruiz" sends it from the Apply page
            // Then the Apply page answers with the same thank-you as any other form
            // And soon after, her application is Approved with no reviewer, she is Active, she is on the program's screening plan, and she gets the welcome email with a sign-in link
        }
    );

    test.fixme('Auto-approve leaves a Do Not Place person for review @card:INT-009', { tag: '@api' }, async () => {
        // Tags: @card:INT-009 @api @op:Intake.autoApproveApplications @system @negative
        // Given a published form "Event day helpers" with Auto-Approve checked
        // And a Contact "Kim Diaz" with Volunteer Status Do Not Place
        // When Kim sends the form with her email
        // Then her application stays Submitted for a coordinator, she stays Do Not Place, and she gets no email
    });

    test.fixme('Auto-approve 200 applications from one batch of events @card:INT-009', { tag: '@api' }, async () => {
        // Tags: @card:INT-009 @api @op:Intake.autoApproveApplications @system @bulk
        // Given 200 submitted applications on an Auto-Approve form, made by the factory
        // When their Application Submitted events arrive in one batch
        // Then all 200 are Approved
        // And the call stays within 7 SOQL queries, 3 DML statements, and 3000 ms of CPU
    });
});
