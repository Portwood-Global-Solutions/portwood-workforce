// Regression script for INT-011 (API, through the Apex REST resources): Intake: applications reach auto-approve through the outbox, and a failed approval is undone.
// Skeleton written by tools/generators/regression from the @card:INT-011 scenarios in
// score/acceptance/int.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

//
// The system call runs as the runner's admin through anonymous Apex; the helpers are in
// intake.guest.ts. Each test makes its own forms and people under names unique to the run.

import { expect, test } from '../../lib/fixtures.ts';
import { eventually, insert, makeForm, query, runApex, runId, setting } from './intake.guest.ts';

const WHY = 'Why do you want to help?';

test.describe('INT-011 Intake: applications reach auto-approve through the outbox, and a failed approval is undone', () => {
    test.fixme(
        'An application from the Apply page is auto-approved through the outbox @card:INT-011',
        { tag: '@api' },
        async () => {
            // Tags: @card:INT-011 @api @op:Intake.autoApproveApplications @system @security
            // Not built: it needs Sender Address set to a verified organization-wide address and Change Data
            // Capture on for Outgoing Provider Request, both org setup the regression runner does not do (and
            // an address is verified only by a person). PW_IntakeAutoApproveServiceTest covers it in Apex.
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

    test('Auto-approve waits for a Sender Address @card:INT-011', { tag: '@api' }, async ({ orgApi }) => {
        // Tags: @card:INT-011 @api @op:Intake.autoApproveApplications @system @negative
        // Given Sender Address in Portwood Settings is blank
        expect(await setting(orgApi, 'PW_Sender_Email__c')).toBeNull();
        const run = runId();

        // And a published form "Event day helpers" with Auto-Approve checked
        // And a published form "General interest" without Auto-Approve
        const helpers = await makeForm(orgApi, {
            name: `Event day helpers ${run}`,
            slug: `int011-auto-${run}`,
            questions: [{ text: WHY, type: 'Long Text', required: true }],
            autoApprove: true
        });
        const general = await makeForm(orgApi, {
            name: `General interest ${run}`,
            slug: `int011-plain-${run}`,
            questions: [{ text: WHY, type: 'Long Text', required: true }]
        });
        const submitted = async (form: { formId: string; programId: string }, lastName: string) =>
            insert(orgApi, 'PW_Application__c', {
                PW_Contact__c: await insert(orgApi, 'Contact', { FirstName: 'Ana', LastName: `${lastName}${run}` }),
                PW_Intake_Form__c: form.formId,
                PW_Program__c: form.programId,
                PW_Status__c: 'Submitted',
                PW_Submitted_On__c: new Date().toISOString()
            });
        const helpersApplication = await submitted(helpers, 'Helper');
        const generalApplication = await submitted(general, 'General');

        // When the system calls Intake.autoApproveApplications for one submitted application on each form
        // Then the "Event day helpers" application's RecordResult has errorKey "PW_Error_Int_No_Sender", and it stays Submitted
        // And the "General interest" application's RecordResult has errorKey "PW_Error_Int_Not_Auto_Approve", and it stays Submitted
        // And no email is queued (the Apex checks its own transaction; it throws on any difference)
        await runApex(
            orgApi,
            [
                `Id helpers = '${helpersApplication}';`,
                `Id general = '${generalApplication}';`,
                'Map<Id, String> keyById = new Map<Id, String>();',
                'for (PW_RecordResultDto result : PW_IntakeServices.autoApprove().autoApproveApplications(new List<Id>{ helpers, general })) {',
                "    Assert.isFalse(result.success, 'nothing is approved');",
                '    keyById.put(result.recordId, result.errorKey);',
                '}',
                "Assert.areEqual('PW_Error_Int_No_Sender', keyById.get(helpers));",
                "Assert.areEqual('PW_Error_Int_Not_Auto_Approve', keyById.get(general));",
                "Assert.areEqual(0, Limits.getEmailInvocations(), 'no email is sent');"
            ].join('\n')
        );
        const rows = await query<{ PW_Status__c: string; PW_Reviewer__c: string | null }>(
            orgApi,
            `SELECT PW_Status__c, PW_Reviewer__c FROM PW_Application__c WHERE Id IN ('${helpersApplication}', '${generalApplication}')`
        );
        expect(rows.map((row) => [row.PW_Status__c, row.PW_Reviewer__c])).toEqual([
            ['Submitted', null],
            ['Submitted', null]
        ]);

        // And PW_ErrorLog has one entry about Sender Address (one a day, so one today however often it runs)
        const senderEntries = () =>
            query(
                orgApi,
                "SELECT Id FROM PW_Error_Log__c WHERE PW_Source__c = 'PW_IntakeAutoApproveSystem' AND CreatedDate = TODAY"
            );
        await eventually('the Sender Address entry is logged', async () => (await senderEntries()).length > 0);
        expect(await senderEntries()).toHaveLength(1);
    });

    test.fixme(
        'An approval that fails part way is undone and left for a coordinator @card:INT-011',
        { tag: '@api' },
        async () => {
            // Tags: @card:INT-011 @api @op:Intake.autoApproveApplications @system @negative
            // Not built: nothing outside Apex can make enrolling in the screening plan throw part way.
            // PW_IntakeAutoApproveServiceTest covers the rollback in Apex.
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
        // Not built: it needs a verified Sender Address, quiet hours set to now, and a coordinator user,
        // none of which the regression runner sets up. PW_IntakeAutoApproveServiceTest and the messaging
        // tests cover it in Apex.
        // Given quiet hours are on right now
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a submitted application from "Ana Ruiz"
        // When "Casey Coordinator" approves it
        // Then the welcome email (PW_Application_Approved) is sent at once, not held for quiet hours
        // And its logged Message shows "(hidden for security)" in place of the sign-in link
    });
});
