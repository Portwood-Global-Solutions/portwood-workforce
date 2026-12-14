// Regression script for INT-011 (API, through the Apex REST resources): Intake: applications reach auto-approve through the outbox, and a failed approval is undone.
// Skeleton written by tools/generators/regression from the @card:INT-011 scenarios in
// score/acceptance/int.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('INT-011 Intake: applications reach auto-approve through the outbox, and a failed approval is undone', () => {
    test.fixme(
        'An application from the Apply page is auto-approved through the outbox @card:INT-011',
        { tag: '@api' },
        async () => {
            // Tags: @card:INT-011 @api @op:Intake.autoApproveApplications @system @security
            // Given Change Data Capture is on for Outgoing Provider Request (PW_Provider_Outbox__c)
            // And Sender Address in Portwood Settings is a verified organization-wide address
            // And a published form "Event day helpers" with Auto-Approve checked, for a program with a screening plan
            // And the site guest has no Create on "Application Submitted" (PW_Application_Submitted__e)
            // When a new person "Ana Ruiz" sends it from the Apply page
            // Then an Outgoing Provider Request with Kind "Application Submitted" is saved for her application, and the guest publishes nothing
            // And within a minute the Automated Process user publishes "Application Submitted" for it
            // And her application is Approved with no reviewer, she is Active, and she is on the program's screening plan
            // And she gets the welcome email from the Sender Address, with a sign-in link that works once
        }
    );

    test.fixme('Auto-approve waits for a Sender Address @card:INT-011', { tag: '@api' }, async () => {
        // Tags: @card:INT-011 @api @op:Intake.autoApproveApplications @system @negative
        // Given Sender Address in Portwood Settings is blank
        // And a published form "Event day helpers" with Auto-Approve checked
        // And a published form "General interest" without Auto-Approve
        // When the system calls Intake.autoApproveApplications for one submitted application on each form
        // Then the "Event day helpers" application's RecordResult has errorKey "PW_Error_Int_No_Sender", and it stays Submitted
        // And the "General interest" application's RecordResult has errorKey "PW_Error_Int_Not_Auto_Approve", and it stays Submitted
        // And no email is queued, and PW_ErrorLog has one entry about Sender Address
    });

    test.fixme(
        'An approval that fails part way is undone and left for a coordinator @card:INT-011',
        { tag: '@api' },
        async () => {
            // Tags: @card:INT-011 @api @op:Intake.autoApproveApplications @system @negative
            // Given 3 submitted applications on an Auto-Approve form, and Sender Address is set
            // And enrolling people in the program's screening plan throws
            // When their Application Submitted events arrive
            // Then all 3 stay Submitted with no reviewer, and their people keep their Volunteer Status
            // And no welcome email or sign-in link is made
            // And PW_ErrorLog has one entry for the batch
        }
    );

    test.fixme('The welcome link is never stored or held @card:INT-011', { tag: '@api' }, async () => {
        // Tags: @card:INT-011 @api @op:Intake.decideApplications @security
        // Given quiet hours are on right now
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a submitted application from "Ana Ruiz"
        // When "Casey Coordinator" approves it
        // Then the welcome email (PW_Application_Approved) is sent at once, not held for quiet hours
        // And its logged Message shows "(hidden for security)" in place of the sign-in link
    });
});
