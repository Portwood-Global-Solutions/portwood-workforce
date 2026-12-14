// Regression script for PLT-015 (API, through the Apex REST resources): Keep shift leads off Placements and event staff off Team Day Requests (A42).
// Skeleton written by tools/generators/regression from the @card:PLT-015 scenarios in
// score/acceptance/plt.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).
//
// The admin sets the scene through the REST API, and writes the Apex-managed shares (reasons
// PW_All_Staff__c and PW_Chapter_Member__c) with anonymous Apex, since only Apex may save a share with
// a custom reason. Each persona then reads and writes through its own session. The scripts use the
// staff personas (lib/personas.ts): Lee Lead stands in for both leads, which is the stricter case, since
// the Placement names him as its Staff Supervisor and A42 leaves no own row. Records the scripts make
// are removed at the end.

import { test, expect } from '../../lib/fixtures.ts';
import type { OrgApi } from '../../../journeys/lib/org-auth.ts';

type Row = Record<string, unknown>;

function data(api: OrgApi, path: string): string {
    return `/services/data/v${api.apiVersion}/${path}`;
}

async function soql(api: OrgApi, query: string): Promise<Row[]> {
    const response = await api.request.get(data(api, `query?q=${encodeURIComponent(query)}`));
    expect(response.ok(), `query ${query.slice(0, 60)}`).toBe(true);
    return ((await response.json()) as { records: Row[] }).records;
}

/** How many rows a persona's query finds: none when it may not read the object at all. */
async function finds(api: OrgApi, query: string): Promise<number> {
    const response = await api.request.get(data(api, `query?q=${encodeURIComponent(query)}`));
    if (!response.ok()) {
        return 0;
    }
    return ((await response.json()) as { totalSize: number }).totalSize;
}

async function create(api: OrgApi, type: string, fields: Row): Promise<string> {
    const response = await api.request.post(data(api, `sobjects/${type}`), { data: fields });
    expect(response.ok(), `create ${type}: ${await response.text()}`).toBe(true);
    return ((await response.json()) as { id: string }).id;
}

async function remove(api: OrgApi, type: string, id: string): Promise<void> {
    await api.request.delete(data(api, `sobjects/${type}/${id}`));
}

async function apex(api: OrgApi, body: string): Promise<void> {
    const response = await api.request.get(
        data(api, `tooling/executeAnonymous/?anonymousBody=${encodeURIComponent(body)}`)
    );
    const result = (await response.json()) as { success?: boolean; compileProblem?: string; exceptionMessage?: string };
    expect(result.success, result.compileProblem ?? result.exceptionMessage ?? '').toBe(true);
}

/** Adds users to a group, skipping those already in it. */
async function addMembers(api: OrgApi, groupDeveloperName: string, userIds: string[]): Promise<void> {
    const ids = userIds.map((id) => `'${id}'`).join(',');
    await apex(
        api,
        `Id g = [SELECT Id FROM Group WHERE DeveloperName = '${groupDeveloperName}' LIMIT 1].Id;
Set<Id> have = new Set<Id>();
for (GroupMember m : [SELECT UserOrGroupId FROM GroupMember WHERE GroupId = :g]) { have.add(m.UserOrGroupId); }
List<GroupMember> rows = new List<GroupMember>();
for (Id u : new List<Id>{${ids}}) { if (!have.contains(u)) { rows.add(new GroupMember(GroupId = g, UserOrGroupId = u)); } }
insert rows;`
    );
}

/** Shares one record Read/Edit with a group, for an Apex sharing reason. */
async function share(api: OrgApi, type: string, recordId: string, groupDeveloperName: string, reason: string) {
    await apex(
        api,
        `Id g = [SELECT Id FROM Group WHERE DeveloperName = '${groupDeveloperName}' LIMIT 1].Id;
insert new ${type}__Share(ParentId = '${recordId}', UserOrGroupId = g, AccessLevel = 'Edit', RowCause = Schema.${type}__Share.RowCause.${reason});`
    );
}

test.describe('PLT-015 Keep shift leads off Placements and event staff off Team Day Requests (A42)', () => {
    test(
        "A shift lead cannot read another lead's Placement @card:PLT-015",
        { tag: '@api' },
        async ({ orgApi, asPersona }) => {
            // Tags: @card:PLT-015 @api @security
            const lee = await asPersona('Lee Lead');
            const casey = await asPersona('Casey Coordinator');
            // Given Chapters is off (the share below is the one Chapters-off records get)
            // And "Leo Lead" and "Lee Lead" hold Portwood Shift Lead and are members of the PW_All_Staff group
            await addMembers(orgApi, 'PW_All_Staff', [await lee.userId(), await casey.userId()]);
            // And a Placement for "Ana Ruiz" with "Lee Lead" as Staff Supervisor, shared Read/Edit with PW_All_Staff for the reason All Staff
            const [role] = await soql(orgApi, 'SELECT Id FROM PW_Role__c LIMIT 1');
            const ana = await create(orgApi, 'Contact', { FirstName: 'Ana', LastName: `Ruiz PLT015 ${Date.now()}` });
            const placement = await create(orgApi, 'PW_Placement__c', {
                PW_Contact__c: ana,
                PW_Role__c: role?.['Id'],
                PW_Status__c: 'Proposed',
                PW_Start_Date__c: new Date().toISOString().slice(0, 10),
                PW_Supervisor_User__c: await lee.userId()
            });
            try {
                await share(orgApi, 'PW_Placement', placement, 'PW_All_Staff', 'PW_All_Staff__c');
                // When Leo queries Placements in user mode, and opens Ana's Placement by its Id
                const found = await finds(lee.api, `SELECT Id FROM PW_Placement__c WHERE Id = '${placement}'`);
                const opened = await lee.api.request.get(data(lee.api, `sobjects/PW_Placement__c/${placement}`));
                // Then Leo finds no Placement, and the record tells him he does not have access
                expect(found).toBe(0);
                expect(opened.ok()).toBe(false);
                // And "Casey Coordinator" can still open and edit Ana's Placement
                const caseyOpens = await casey.api.request.get(
                    data(casey.api, `sobjects/PW_Placement__c/${placement}`)
                );
                expect(caseyOpens.ok()).toBe(true);
                const caseyEdits = await casey.api.request.patch(
                    data(casey.api, `sobjects/PW_Placement__c/${placement}`),
                    {
                        data: { PW_Hours_Per_Week__c: 6 }
                    }
                );
                expect(caseyEdits.ok(), await caseyEdits.text()).toBe(true);
            } finally {
                await remove(orgApi, 'PW_Placement__c', placement);
                await remove(orgApi, 'Contact', ana);
            }
        }
    );

    test(
        "Event staff cannot read or edit another event's Team Day Request @card:PLT-015",
        { tag: '@api' },
        async ({ orgApi, asPersona }) => {
            // Tags: @card:PLT-015 @api @security
            const evan = await asPersona('Erin Events');
            const casey = await asPersona('Casey Coordinator');
            const stamp = Date.now();
            // Given Chapters is on, and "Evan Events" holds Portwood Event Staff and is on the North chapter's staff
            const north = await create(orgApi, 'PW_Chapter__c', { Name: `North PLT015 ${stamp}` });
            const groupName = `PW_PLT015_North_${stamp}`;
            const groupId = await create(orgApi, 'Group', {
                Name: `North PLT015 ${stamp}`,
                DeveloperName: groupName,
                Type: 'Regular'
            });
            const staff = [await evan.userId(), await casey.userId()];
            for (const userId of staff) {
                await create(orgApi, 'PW_Chapter_Staff__c', { PW_Chapter__c: north, PW_User__c: userId });
            }
            await addMembers(orgApi, groupName, staff);
            await addMembers(orgApi, 'PW_All_Staff', staff);
            // And a Team Day Request from "Acme Builders" for the "Spring Fun Run" event that other staff run, in the North chapter, shared Read/Edit with the North chapter's group and with PW_All_Staff
            const [event] = await soql(orgApi, 'SELECT Id FROM PW_Event__c LIMIT 1');
            const acme = await create(orgApi, 'PW_Team_Day_Request__c', {
                PW_Company_Name__c: 'Acme Builders',
                PW_Headcount__c: 10,
                PW_Status__c: 'New',
                PW_Chapter__c: north,
                PW_Event__c: event?.['Id']
            });
            try {
                await share(orgApi, 'PW_Team_Day_Request', acme, groupName, 'PW_Chapter_Member__c');
                await share(orgApi, 'PW_Team_Day_Request', acme, 'PW_All_Staff', 'PW_All_Staff__c');
                // When Evan queries Team Day Requests in user mode, and saves a new Headcount on Acme's request
                const found = await finds(evan.api, `SELECT Id FROM PW_Team_Day_Request__c WHERE Id = '${acme}'`);
                const saved = await evan.api.request.patch(data(evan.api, `sobjects/PW_Team_Day_Request__c/${acme}`), {
                    data: { PW_Headcount__c: 25 }
                });
                // Then Evan finds no request, and the save is refused for lack of access
                expect(found).toBe(0);
                expect(saved.ok()).toBe(false);
                // And "Casey Coordinator" can still open and edit Acme's request
                const caseyOpens = await casey.api.request.get(
                    data(casey.api, `sobjects/PW_Team_Day_Request__c/${acme}`)
                );
                expect(caseyOpens.ok()).toBe(true);
                const caseyEdits = await casey.api.request.patch(
                    data(casey.api, `sobjects/PW_Team_Day_Request__c/${acme}`),
                    {
                        data: { PW_Headcount__c: 30 }
                    }
                );
                expect(caseyEdits.ok(), await caseyEdits.text()).toBe(true);
                const [after] = await soql(
                    orgApi,
                    `SELECT PW_Headcount__c FROM PW_Team_Day_Request__c WHERE Id = '${acme}'`
                );
                expect(after?.['PW_Headcount__c']).toBe(30);
            } finally {
                await remove(orgApi, 'PW_Team_Day_Request__c', acme);
                await remove(orgApi, 'PW_Chapter__c', north);
                await remove(orgApi, 'Group', groupId);
            }
        }
    );
});
