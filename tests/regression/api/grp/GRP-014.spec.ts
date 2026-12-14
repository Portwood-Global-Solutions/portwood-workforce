// Regression script for GRP-014 (API, through the Apex REST resources): Groups service: take members out of a group.
// Skeleton written by tools/generators/regression from the @card:GRP-014 scenarios in
// score/acceptance/grp.feature; filled in by GRP-010, a test writer other than GRP-014's builder.
// How the Givens are met: see groups.ts beside this file.

import { expect, test } from '../../lib/fixtures.ts';
import {
    addMembers,
    apexPeople,
    apexRolledBack,
    count,
    expectWithin,
    measured,
    membersOf,
    ok,
    person,
    query,
    RUN,
    saveGroup,
    staff,
    yearsAgo,
    type Budget
} from './groups.ts';

interface RecordResult {
    recordId: string | null;
    success: boolean;
    errorKey: string | null;
}

test.describe('GRP-014 Groups service: take members out of a group', () => {
    test(
        'Staff take members out of a group from its record @card:GRP-014',
        { tag: '@api' },
        async ({ asPersona, orgApi }) => {
            // Tags: @card:GRP-014 @api @op:Groups.removeMembers
            const casey = await asPersona('Casey Coordinator');
            // And a group "Acme Team" led by "Pat Morgan", with members "Ana Ruiz" and "Ben Cole"
            const pat = await person(casey.api, 'Pat Morgan', { birthdate: yearsAgo(45) });
            const acme = await saveGroup(casey, `Acme Team ${RUN}`, 'Company Team', pat);
            const ana = await person(casey.api, 'Ana Ruiz', { birthdate: yearsAgo(30) });
            const ben = await person(casey.api, 'Ben Cole', { birthdate: yearsAgo(31) });
            await addMembers(casey, acme.groupId, [
                { contactId: ana, role: 'Member', firstName: 'Ana', lastName: 'Ruiz' },
                { contactId: ben, role: 'Member', firstName: 'Ben', lastName: 'Cole' }
            ]);
            const rows = await membersOf(orgApi, acme.groupId);
            const memberOf = (contactId: string) => rows.find((row) => row.PW_Contact__c === contactId)?.Id as string;
            // When the coordinator takes Ana and Pat out of the group
            const results = await ok<RecordResult[]>(
                await staff(casey, 'removeMembers', { memberIds: [memberOf(ana), memberOf(pat)] })
            );
            // Then each gets a successful result and their Group Member records are gone
            expect(results.map((row) => row.success)).toEqual([true, true]);
            const left = await membersOf(orgApi, acme.groupId);
            expect(left.map((row) => row.PW_Contact__c)).toEqual([ben]);
            // And their Contacts stay
            expect(await count(orgApi, `SELECT Id FROM Contact WHERE Id IN ('${ana}', '${pat}')`)).toBe(2);
            // And "Acme Team" has a blank Leader, and Ben is still a member
            const [group] = await query<{ PW_Leader__c: string | null }>(
                orgApi,
                `SELECT PW_Leader__c FROM PW_Volunteer_Group__c WHERE Id = '${acme.groupId}'`
            );
            expect(group.PW_Leader__c ?? null).toBeNull();
        }
    );

    test(
        'Taking out the last adult of a group with a minor is refused for that member @card:GRP-014',
        { tag: '@api' },
        async ({ asPersona, orgApi }) => {
            // Tags: @card:GRP-014 @api @op:Groups.removeMembers @negative
            const casey = await asPersona('Casey Coordinator');
            // And a group "Rivera Family" whose only members are "Maria Rivera" (Leader) and "Leo Rivera" (Minor)
            const maria = await person(casey.api, 'Maria Rivera', { birthdate: yearsAgo(40) });
            const rivera = await saveGroup(casey, `Rivera Family ${RUN}`, 'Family', maria);
            const leo = await person(casey.api, 'Leo Rivera', { birthdate: yearsAgo(15), guardianId: maria });
            await addMembers(casey, rivera.groupId, [
                { contactId: leo, role: 'Minor', firstName: 'Leo', lastName: 'Rivera' }
            ]);
            const mariaMember = (await membersOf(orgApi, rivera.groupId)).find((row) => row.PW_Contact__c === maria)
                ?.Id as string;
            // When the coordinator takes Maria out of the group
            const results = await ok<RecordResult[]>(await staff(casey, 'removeMembers', { memberIds: [mariaMember] }));
            // Then Maria's result is refused with "PW_Error_Grp_Minor_Needs_Guardian"
            expect(results).toEqual([
                expect.objectContaining({ success: false, errorKey: 'PW_Error_Grp_Minor_Needs_Guardian' })
            ]);
            // And Maria is still a member
            expect((await membersOf(orgApi, rivera.groupId)).map((row) => row.Id)).toContain(mariaMember);
        }
    );

    test('Take 200 members out of groups in one call @card:GRP-014', { tag: '@api' }, async () => {
        // Tags: @card:GRP-014 @api @op:Groups.removeMembers @bulk
        // Given 200 Group Members made by the factory, none of them a group's last adult with a minor
        // (run as the admin and rolled back)
        const result = await apexRolledBack<Budget & { ok: number; left: number }>(
            [
                apexPeople(200, 'Leaver'),
                'List<PW_Volunteer_Group__c> groups = new List<PW_Volunteer_Group__c>();',
                `for (Integer i = 0; i < 10; i++) { groups.add(new PW_Volunteer_Group__c(Name = 'Leavers ${RUN} ' + i, PW_Group_Type__c = 'Other', PW_Active__c = true)); }`,
                'insert groups;',
                'List<PW_Group_Member__c> members = new List<PW_Group_Member__c>();',
                "for (Integer i = 0; i < 200; i++) { members.add(new PW_Group_Member__c(PW_Volunteer_Group__c = groups[Math.mod(i, 10)].Id, PW_Contact__c = people[i].Id, PW_Member_Type__c = 'Member')); }",
                'insert members;',
                'List<Id> ids = new List<Id>(new Map<Id, PW_Group_Member__c>(members).keySet());',
                'List<PW_RecordResultDto> answer;',
                // When the coordinator takes all 200 out
                measured('answer = PW_GroupsServices.roster().removeMembers(ids);'),
                "Integer ok = 0; for (PW_RecordResultDto r : answer) { if (r.success) ok++; } out.put('ok', ok);",
                "out.put('left', [SELECT COUNT() FROM PW_Group_Member__c WHERE Id IN :ids]);"
            ].join('\n')
        );
        // Then there are 200 successful results
        expect(result.ok).toBe(200);
        expect(result.left).toBe(0);
        // And the call stays within 2 SOQL queries, 2 DML statements, and 1000 ms of CPU
        expectWithin(result, { soql: 2, dml: 2, cpu: 1000 });
    });
});
