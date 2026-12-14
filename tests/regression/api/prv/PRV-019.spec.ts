// Regression script for PRV-019 (API, through the Apex REST resources): Outbox: publish Portwood events as the Automated Process user.
// Skeleton written by tools/generators/regression from the @card:PRV-019 scenarios in
// score/acceptance/prv.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import type { APIRequestContext } from '@playwright/test';
import { test, expect } from '../../lib/fixtures.ts';
import type { OrgApi } from '../../../journeys/lib/org-auth.ts';

// The change event reaches the trigger about 16 seconds after the save; allow for a slow org.
const SEND_WAIT_MS = 120_000;
// Long enough for a second change event to reach the trigger, if one fired.
const QUIET_WAIT_MS = 45_000;

async function query<T>(api: OrgApi, soql: string): Promise<T[]> {
    const response = await api.request.get(`/services/data/v${api.apiVersion}/query`, { params: { q: soql } });
    expect(response.status(), 'The query runs').toBe(200);
    return ((await response.json()) as { records: T[] }).records;
}

/** Runs Apex as the runner's admin, through the Tooling API; fails the test when it does not compile or run. */
async function runApex(request: APIRequestContext, apiVersion: string, body: string): Promise<void> {
    const response = await request.get(`/services/data/v${apiVersion}/tooling/executeAnonymous`, {
        params: { anonymousBody: body }
    });
    expect(response.status(), 'The Apex runs').toBe(200);
    const result = (await response.json()) as {
        success: boolean;
        compileProblem?: string;
        exceptionMessage?: string;
    };
    expect(result.compileProblem ?? result.exceptionMessage ?? '', 'No Apex error').toBe('');
    expect(result.success, 'The Apex succeeds').toBe(true);
}

interface EventRow {
    Id: string;
    PW_Kind__c: string;
    PW_Record_Id__c: string;
    PW_Correlation_Id__c: string | null;
    PW_Sent_On__c: string | null;
    LastModifiedBy: { UserType: string } | null;
}

// The sample data stands an application in for "APP-1". Loading it needs SET-017 once the guard
// triggers (PRV-015, PRV-016) are in the org, so without one the publish steps wait as fixme.
const NEEDS_SAMPLE_DATA =
    'No application in the sample data: reloading it with the guard triggers on needs SET-017 (the scratch-only seed loader)';

test.describe('PRV-019 Outbox: publish Portwood events as the Automated Process user', () => {
    test(
        'No Portwood permission set, and not the site guest, has Create on Application Submitted @card:PRV-019',
        { tag: '@api' },
        async ({ orgApi: api }) => {
            // And no Portwood permission set, and not the site guest, has Create on "Application Submitted" (PW_Application_Submitted__e)
            const creators = await query<{ Parent: { Name: string } }>(
                api,
                "SELECT Parent.Name FROM ObjectPermissions WHERE SobjectType = 'PW_Application_Submitted__e' " +
                    "AND PermissionsCreate = true AND (Parent.Name LIKE 'PW%' OR Parent.Profile.UserType = 'Guest')"
            );
            expect(
                creators.map((grant) => grant.Parent.Name),
                'No Portwood permission set or guest may publish it'
            ).toEqual([]);
        }
    );

    test(
        'A Portwood event saved to the outbox is published by the Automated Process user @card:PRV-019',
        { tag: '@api' },
        async ({ orgApi: api }) => {
            // Tags: @card:PRV-019 @api @op:ProviderSlots.publishOutboxEvents @system @security
            // Given Change Data Capture is on for Outgoing Provider Request (PW_Provider_Outbox__c)
            // And no Portwood permission set, and not the site guest, has Create on "Application Submitted" (PW_Application_Submitted__e)
            // (checked in the test above)

            // When PW_OutboxEvents saves an Outgoing Provider Request with Kind "Application Submitted" for Application "APP-1"
            // An application from the sample data stands for "APP-1"; the Apply page that saves the row comes with INT-013.
            const application = (
                await query<{ Id: string; PW_Contact__c: string }>(
                    api,
                    'SELECT Id, PW_Contact__c FROM PW_Application__c ORDER BY CreatedDate LIMIT 1'
                )
            )[0];
            test.fixme(application === undefined, NEEDS_SAMPLE_DATA);
            const savedAfter = new Date(Date.now() - 1000).toISOString().replace(/\.\d{3}Z$/, 'Z');
            await runApex(
                api.request,
                api.apiVersion,
                `PW_OutboxEvents.queue(PW_OutboxEvents.APPLICATION_SUBMITTED, '${application.Id}', ` +
                    `new Map<String, Object>{ PW_OutboxEvents.PERSON_ID => '${application.PW_Contact__c}' });`
            );

            // Then within a minute one "Application Submitted" event for "APP-1" is published, and its CreatedById is the Automated Process user
            // And the row has Sent On set, and no Provider Request event (PW_Provider_Request__e) is published for it
            const soql =
                'SELECT Id, PW_Kind__c, PW_Record_Id__c, PW_Correlation_Id__c, PW_Sent_On__c, LastModifiedBy.UserType ' +
                `FROM PW_Provider_Outbox__c WHERE PW_Record_Id__c = '${application.Id}' AND CreatedDate >= ${savedAfter} ` +
                'ORDER BY CreatedDate DESC LIMIT 1';
            let row: EventRow | undefined;
            await expect
                .poll(
                    async () => {
                        row = (await query<EventRow>(api, soql))[0];
                        return row?.PW_Sent_On__c ?? null;
                    },
                    { timeout: SEND_WAIT_MS, intervals: [5_000] }
                )
                .not.toBeNull();
            expect(row?.PW_Kind__c, 'An event row').toBe('Application Submitted');
            // Sent On is set only when the publish succeeded, by the change-event trigger, so the row was
            // last changed by the user the trigger runs as, who published the event.
            expect(row?.LastModifiedBy?.UserType, 'Published by the Automated Process user').toBe('AutomatedProcess');
            // A Provider Request event needs a Correlation ID to be signed and answered; an event row has none.
            expect(row?.PW_Correlation_Id__c ?? null, 'Never a provider request').toBeNull();

            // When the row changes again
            const sentOn = row?.PW_Sent_On__c;
            await runApex(
                api.request,
                api.apiVersion,
                `update new PW_Provider_Outbox__c(Id = '${row?.Id}', PW_Attempts__c = 1);`
            );
            // Then no second event is published
            await new Promise((resolve) => setTimeout(resolve, QUIET_WAIT_MS));
            const after = (await query<EventRow>(api, soql))[0];
            expect(after.PW_Sent_On__c, 'Sent once').toBe(sentOn);
            expect(after.LastModifiedBy?.UserType, 'The trigger wrote nothing more').not.toBe('AutomatedProcess');
        }
    );
});
