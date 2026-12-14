// Regression script for INT-014 (API, through the Apex REST resources): Intake: the same database work for known and unknown emails, and staff can see new applicants.
// Skeleton written by tools/generators/regression from the @card:INT-014 scenarios in
// score/acceptance/int.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

//
// The site guest's calls go through the portal site as the Apply page sends them; the helpers are in
// intake.guest.ts. The work each submission costs is read from the site guest's debug logs: a trace
// flag at Apex Profiling INFO logs the limits used, and the test removes the flag and logs after.

import type { OrgApi } from '../../../journeys/lib/org-auth.ts';
import { expect, test } from '../../lib/fixtures.ts';
import {
    applicationsFor,
    eventually,
    insert,
    makeForm,
    portalSite,
    query,
    readForm,
    resetNetworkLimit,
    runId,
    sendExpectingThanks,
    setting,
    submissionFor,
    waitLikeAPerson,
    expectNoLostApplications
} from './intake.guest.ts';

const WHY = 'Why do you want to help?';

interface Work {
    queries: number;
    dmlStatements: number;
    dmlRows: number;
}

async function tooling(api: OrgApi, sobject: string, fields: Record<string, unknown>): Promise<string> {
    const response = await api.request.post(`/services/data/v${api.apiVersion}/tooling/sobjects/${sobject}`, {
        data: fields
    });
    const text = await response.text();
    expect(response.status(), `${sobject} made: ${text.slice(0, 300)}`).toBe(201);
    return (JSON.parse(text) as { id: string }).id;
}

async function toolingDelete(api: OrgApi, sobject: string, id: string): Promise<void> {
    await api.request.delete(`/services/data/v${api.apiVersion}/tooling/sobjects/${sobject}/${id}`);
}

/** The limits the default namespace had used at the end of a logged request. */
function workIn(log: string): Work {
    const block = log.split('LIMIT_USAGE_FOR_NS|(default)|').pop() ?? '';
    const used = (name: string) => Number(new RegExp(`${name}: (\\d+) out of`).exec(block)?.[1] ?? Number.NaN);
    return {
        queries: used('Number of SOQL queries'),
        dmlStatements: used('Number of DML statements'),
        dmlRows: used('Number of DML rows')
    };
}

test.describe('INT-014 Intake: the same database work for known and unknown emails, and staff can see new applicants', () => {
    test.beforeEach(async ({ orgApi }) => {
        await resetNetworkLimit(orgApi);
    });

    test.afterEach(async ({ orgApi }) => {
        await expectNoLostApplications(orgApi);
    });

    test(
        'Known and unknown emails cost the public form the same work @card:INT-014',
        { tag: '@api' },
        async ({ orgApi }) => {
            // Tags: @card:INT-014 @api @guest @security
            // Given Make Households is on
            expect(await setting(orgApi, 'PW_Make_Households__c')).toBe(true);
            const run = runId();
            const site = await portalSite(orgApi);
            const slug = `int014-work-${run}`;
            await makeForm(orgApi, {
                name: `Volunteer With Us ${run}`,
                slug,
                questions: [{ text: WHY, type: 'Long Text', required: true }]
            });

            // And a Contact "Ava Reed" with email "ava.reed@example.org"
            const avaEmail = `ava.reed.${run}@example.org`;
            const avaId = await insert(orgApi, 'Contact', {
                FirstName: 'Ava',
                LastName: `Reed${run}`,
                Phone: '555-0100',
                Email: avaEmail
            });
            type ContactRow = { Phone: string; LastName: string; LastModifiedDate: string; AccountId: string | null };
            const avaContact = async () =>
                (
                    await query<ContactRow>(
                        orgApi,
                        `SELECT Phone, LastName, LastModifiedDate, AccountId FROM Contact WHERE Id = '${avaId}'`
                    )
                )[0];
            await eventually('Ava has her household Account', async () => (await avaContact()).AccountId !== null);
            const avaBefore = await avaContact();
            const newEmail = `new.person.${run}@example.org`;

            const [site0] = await query<{ GuestUserId: string }>(
                orgApi,
                "SELECT GuestUserId FROM Site WHERE Name = 'PW_Volunteer_Portal'"
            );
            const guestId = site0.GuestUserId;
            const levelId = await tooling(orgApi, 'DebugLevel', {
                DeveloperName: `PW_Regression_${run}`,
                MasterLabel: `PW_Regression_${run}`,
                ApexCode: 'ERROR',
                ApexProfiling: 'INFO',
                Callout: 'NONE',
                Database: 'NONE',
                System: 'NONE',
                Validation: 'NONE',
                Visualforce: 'NONE',
                Workflow: 'NONE'
            });
            const start = new Date(Date.now() - 60_000);
            const flagId = await tooling(orgApi, 'TraceFlag', {
                TracedEntityId: guestId,
                DebugLevelId: levelId,
                LogType: 'USER_DEBUG',
                StartDate: start.toISOString(),
                ExpirationDate: new Date(Date.now() + 15 * 60_000).toISOString()
            });
            const logIds: string[] = [];
            try {
                // When the site guest applies once as Ava and once as "New Person" with email "new.person@example.org"
                const form = await readForm(orgApi, site, slug);
                await waitLikeAPerson(orgApi);
                await sendExpectingThanks(
                    orgApi,
                    site,
                    submissionFor(form, {
                        firstName: 'Ava',
                        lastName: `Reed${run}`,
                        email: avaEmail,
                        phone: '555-0199'
                    })
                );
                await sendExpectingThanks(
                    orgApi,
                    site,
                    submissionFor(form, {
                        firstName: 'New',
                        lastName: `Person${run}`,
                        email: newEmail,
                        phone: '555-0199'
                    })
                );

                // Then both submissions make the same number of queries, DML statements, and DML rows
                let logs: { Id: string }[] = [];
                await eventually('both submissions are logged', async () => {
                    logs = await query<{ Id: string }>(
                        orgApi,
                        `SELECT Id FROM ApexLog WHERE LogUserId = '${guestId}' AND StartTime >= ${start.toISOString().replace(/\.\d+Z$/, 'Z')} ` +
                            "AND Operation LIKE '%submitApplication%' ORDER BY StartTime"
                    );
                    return logs.length >= 2;
                });
                logIds.push(...logs.map((log) => log.Id));
                const work = await Promise.all(
                    logs.slice(-2).map(async (log) => {
                        const response = await orgApi.request.get(
                            `/services/data/v${orgApi.apiVersion}/sobjects/ApexLog/${log.Id}/Body`
                        );
                        return workIn(await response.text());
                    })
                );
                expect(work[0].queries, 'the log shows the limits used').not.toBeNaN();
                expect(work[1]).toEqual(work[0]);

                // And Ava's application has an As sent answer with the name and phone typed, and her Contact is unchanged
                const [avaApplication] = await applicationsFor(orgApi, avaEmail);
                expect(avaApplication?.PW_Matched_Existing__c).toBe(true);
                const asSent = await query<{ PW_Answer_Text__c: string }>(
                    orgApi,
                    'SELECT PW_Answer_Text__c FROM PW_Application_Answer__c ' +
                        `WHERE PW_Application__c = '${avaApplication.Id}' AND PW_Question_Text__c = 'As sent'`
                );
                expect(asSent.map((answer) => answer.PW_Answer_Text__c)).toEqual([`Ava Reed${run}, 555-0199`]);
                expect(await avaContact()).toEqual(avaBefore);

                // And New Person gets a household Account from the follow-up, not in the guest's transaction
                let accountId: string | null = null;
                await eventually('New Person has a household Account', async () => {
                    const [row] = await query<{ AccountId: string | null }>(
                        orgApi,
                        `SELECT AccountId FROM Contact WHERE Email = '${newEmail}'`
                    );
                    accountId = row?.AccountId ?? null;
                    return accountId !== null;
                });
                const [account] = await query<{ CreatedById: string }>(
                    orgApi,
                    `SELECT CreatedById FROM Account WHERE Id = '${accountId}'`
                );
                expect(account.CreatedById).not.toBe(guestId);
            } finally {
                await toolingDelete(orgApi, 'TraceFlag', flagId);
                await toolingDelete(orgApi, 'DebugLevel', levelId);
                for (const id of logIds) {
                    await orgApi.request.delete(`/services/data/v${orgApi.apiVersion}/sobjects/ApexLog/${id}`);
                }
            }
        }
    );

    test.fixme(
        'A coordinator can open a person who applied on the Apply page @card:INT-014',
        { tag: '@api' },
        async () => {
            // Tags: @card:INT-014 @api
            // Not built: the regression runner has no coordinator user yet (no script signs in as a
            // Portwood Coordinator), and making one takes a Salesforce license. PW_IntakeSameWorkTest
            // and the review queue's Apex tests cover the sharing in Apex.
            // Given "Casey Coordinator" holds Portwood Coordinator
            // When the site guest applies as "New Person" and the follow-up has run
            // Then Casey can open New Person's Contact from the review queue, and the queue shows the name
        }
    );
});
