// Regression script for GRP-011 (API, through the Apex REST resources): Groups service: list groups and open one.
// Skeleton written by tools/generators/regression from the @card:GRP-011 scenarios in
// score/acceptance/grp.feature; filled in by GRP-010, a test writer other than GRP-011's builder.
// How the Givens are met: see groups.ts beside this file. Group names carry the run's mark.

import { expect, test } from '../../lib/fixtures.ts';
import {
    addMembers,
    apexRolledBack,
    currentWaiver,
    expectRefused,
    expectWithin,
    measured,
    newAdults,
    ok,
    person,
    remove,
    RUN,
    saveGroup,
    staff,
    yearsAgo,
    type Budget,
    type GroupDetail,
    type GroupView
} from './groups.ts';

test.describe('GRP-011 Groups service: list groups and open one', () => {
    test('Staff list groups with their member counts @card:GRP-011', { tag: '@api' }, async ({ asPersona }) => {
        // Tags: @card:GRP-011 @api @op:Groups.listGroups
        const casey = await asPersona('Casey Coordinator');
        // And groups "Rivera Family" with 4 members, "Acme Team" with 12 members, and "Book Club" with no leader and 2 members
        const rivera = await saveGroup(
            casey,
            `Rivera Family ${RUN}`,
            'Family',
            await person(casey.api, 'Maria Rivera')
        );
        await addMembers(casey, rivera.groupId, newAdults(3, 'Rivera'));
        const acme = await saveGroup(casey, `Acme Team ${RUN}`, 'Company Team', await person(casey.api, 'Pat Morgan'));
        await addMembers(casey, acme.groupId, newAdults(11, 'Acme'));
        const book = await saveGroup(casey, `Book Club ${RUN}`, 'Community Group');
        await addMembers(casey, book.groupId, newAdults(2, 'Reader'));
        // When the coordinator lists groups sorted by Largest
        const rows = await ok<GroupView[]>(await staff(casey, 'listGroups', { sortBy: 'Largest' }));
        const ours = rows.filter((row) => [rivera.groupId, acme.groupId, book.groupId].includes(row.groupId));
        // Then the answer has "Acme Team" (12), "Rivera Family" (4), then "Book Club" (2)
        expect(ours.map((row) => [row.groupId, row.memberCount])).toEqual([
            [acme.groupId, 12],
            [rivera.groupId, 4],
            [book.groupId, 2]
        ]);
        // And the whole answer is in Largest order
        const counts = rows.map((row) => row.memberCount);
        expect(counts).toEqual([...counts].sort((a, b) => b - a));
        // And "Book Club" has a blank leader name
        expect(ours[2].leaderName ?? '').toBe('');
    });

    test('Staff open a group with its members @card:GRP-011', { tag: '@api' }, async ({ asPersona, orgApi }) => {
        // Tags: @card:GRP-011 @api @op:Groups.getGroup
        const casey = await asPersona('Casey Coordinator');
        // And a group "Rivera Family" led by "Maria Rivera", with members "Leo Rivera" (a minor whose waiver is
        // current) and "Ana Rivera" (no waiver)
        const maria = await person(casey.api, 'Maria Rivera', { birthdate: yearsAgo(40) });
        const rivera = await saveGroup(casey, 'Rivera Family', 'Family', maria);
        const leo = await person(casey.api, 'Leo Rivera', { birthdate: yearsAgo(15), guardianId: maria });
        const ana = await person(casey.api, 'Ana Rivera', { birthdate: yearsAgo(35) });
        await addMembers(casey, rivera.groupId, [
            { contactId: leo, role: 'Minor', firstName: 'Leo', lastName: 'Rivera' },
            { contactId: ana, role: 'Member', firstName: 'Ana', lastName: 'Rivera' }
        ]);
        await currentWaiver(orgApi, leo);
        // When the coordinator opens "Rivera Family"
        const detail = await ok<GroupDetail>(await staff(casey, 'getGroup', { groupId: rivera.groupId }));
        // Then the answer has details for "Rivera Family" with memberCount 3
        expect(detail.details).toMatchObject({ groupId: rivera.groupId, name: 'Rivera Family', memberCount: 3 });
        // And the members are Maria (Leader), Leo (Minor, waiverCurrent true), and Ana (Member, waiverCurrent false)
        const byContact = new Map(detail.members.map((member) => [member.contactId, member]));
        expect(detail.members).toHaveLength(3);
        expect(byContact.get(maria)).toMatchObject({ role: 'Leader' });
        expect(byContact.get(leo)).toMatchObject({ role: 'Minor', minor: true, waiverCurrent: true });
        expect(byContact.get(ana)).toMatchObject({ role: 'Member', waiverCurrent: false });
    });

    test(
        'Opening a group that is gone answers Not Found @card:GRP-011',
        { tag: '@api' },
        async ({ asPersona, orgApi }) => {
            // Tags: @card:GRP-011 @api @op:Groups.getGroup @negative
            const casey = await asPersona('Casey Coordinator');
            // And a group "Old Team" that was deleted
            const old = await saveGroup(casey, `Old Team ${RUN}`, 'Company Team');
            await remove(orgApi, 'PW_Volunteer_Group__c', old.groupId);
            // When the coordinator opens "Old Team" by its Id
            const response = await staff(casey, 'getGroup', { groupId: old.groupId });
            // Then the call is refused with "PW_Error_Not_Found" and status 404
            await expectRefused(response, 404, 'PW_Error_Not_Found');
        }
    );

    test('List 200 groups in one call @card:GRP-011', { tag: '@api' }, async () => {
        // Tags: @card:GRP-011 @api @op:Groups.listGroups @bulk
        // Run as the admin and rolled back: 200 active groups made for the call, then the call measured.
        const result = await apexRolledBack<Budget & { ours: string[] }>(
            [
                'List<PW_Volunteer_Group__c> groups = new List<PW_Volunteer_Group__c>();',
                `for (Integer i = 0; i < 200; i++) { groups.add(new PW_Volunteer_Group__c(Name = 'Bulk ${RUN} ' + String.valueOf(i).leftPad(3, '0'), PW_Group_Type__c = 'Other', PW_Active__c = true)); }`,
                'insert groups;',
                'List<PW_GroupViewDto> answer;',
                measured("answer = PW_GroupsServices.directory().listGroups('Name', null);"),
                "List<String> ours = new List<String>(); for (PW_GroupViewDto v : answer) { if (v.name.startsWith('Bulk " +
                    RUN +
                    "')) ours.add(v.name); }",
                "out.put('ours', ours);"
            ].join('\n')
        );
        // Then the answer has 200 groups in name order
        expect(result.ours).toHaveLength(200);
        expect(result.ours).toEqual([...result.ours].sort());
        // And the call stays within 2 SOQL queries, 0 DML statements, and 1500 ms of CPU
        expectWithin(result, { soql: 2, dml: 0, cpu: 1500 });
    });
});
