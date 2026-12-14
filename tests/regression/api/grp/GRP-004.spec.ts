// Regression script for GRP-004 (API, through the Apex REST resources): Manage groups and families.
// Skeleton written by tools/generators/regression from the @card:GRP-004 scenarios in
// score/acceptance/grp.feature; filled in by GRP-010. The API half of each scenario: the calls the
// Groups screen makes (saveGroup, addMembers, listGroups, getGroup) as Casey Coordinator. The screen
// itself is driven in tests/regression/ui/grp/GRP-004.spec.ts. See groups.ts beside this file.

import { expect, test } from '../../lib/fixtures.ts';
import {
    addMembers,
    expectRefused,
    membersOf,
    ok,
    person,
    RUN,
    saveGroup,
    staff,
    yearsAgo,
    type GroupDetail,
    type GroupView
} from './groups.ts';

test.describe('GRP-004 Manage groups and families', () => {
    test(
        'A coordinator creates a family with three members @card:GRP-004',
        { tag: '@api' },
        async ({ asPersona, orgApi }) => {
            // Tags: @card:GRP-004 @api @ui @op:Groups.saveGroup @op:Groups.addMembers
            const casey = await asPersona('Casey Coordinator');
            // And adult volunteers "Maria Rivera" and "Carlos Rivera"
            const maria = await person(casey.api, 'Maria Rivera', { birthdate: yearsAgo(40) });
            const carlos = await person(casey.api, 'Carlos Rivera', { birthdate: yearsAgo(42) });
            const name = `Rivera Family ${RUN}`;
            // When the coordinator makes "Rivera Family" (Family) with Maria as leader, Carlos as member, and
            // "Leo Rivera" born 15 years ago as a minor with Maria as guardian
            const family = await saveGroup(casey, name, 'Family', maria);
            const leo = await person(casey.api, 'Leo Rivera', { birthdate: yearsAgo(15), guardianId: maria });
            await addMembers(casey, family.groupId, [
                { contactId: carlos, role: 'Member', firstName: 'Carlos', lastName: 'Rivera' },
                { contactId: leo, role: 'Minor', firstName: 'Leo', lastName: 'Rivera' }
            ]);
            // Then a Volunteer Group "Rivera Family" with Group Type "Family" exists with 3 Group Member records
            const members = await membersOf(orgApi, family.groupId);
            expect(new Map(members.map((row) => [row.PW_Contact__c, row.PW_Member_Type__c]))).toEqual(
                new Map([
                    [maria, 'Leader'],
                    [carlos, 'Member'],
                    [leo, 'Minor']
                ])
            );
            // And the Groups list shows "Rivera Family" with 3 members
            const list = await ok<GroupView[]>(await staff(casey, 'listGroups', { sortBy: 'Newest' }));
            expect(list.find((row) => row.groupId === family.groupId)).toMatchObject({
                name,
                kind: 'Family',
                memberCount: 3
            });
        }
    );

    test('A group leader is named @card:GRP-004', { tag: '@api' }, async ({ asPersona, orgApi }) => {
        // Tags: @card:GRP-004 @api @ui @op:Groups.saveGroup
        const casey = await asPersona('Casey Coordinator');
        // And "Oak Street Neighbors" (Community Group) with members "Ana Ruiz" and "Ben Cole" and no leader yet
        const name = `Oak Street Neighbors ${RUN}`;
        const oak = await saveGroup(casey, name, 'Community Group');
        const ana = await person(casey.api, 'Ana Ruiz', { birthdate: yearsAgo(30) });
        const ben = await person(casey.api, 'Ben Cole', { birthdate: yearsAgo(31) });
        await addMembers(casey, oak.groupId, [
            { contactId: ana, role: 'Member', firstName: 'Ana', lastName: 'Ruiz' },
            { contactId: ben, role: 'Member', firstName: 'Ben', lastName: 'Cole' }
        ]);
        // When the coordinator picks Ana as the leader and saves
        const saved = await saveGroup(casey, name, 'Community Group', ana, { groupId: oak.groupId });
        // Then the group's Leader is Ana, and the screen shows Ana as the leader
        expect(saved.leaderName).toBe('Ana Ruiz');
        // And Ana's Group Member record has Member Type "Leader"
        const members = await membersOf(orgApi, oak.groupId);
        expect(members.filter((row) => row.PW_Contact__c === ana).map((row) => row.PW_Member_Type__c)).toEqual([
            'Leader'
        ]);
        const detail = await ok<GroupDetail>(await staff(casey, 'getGroup', { groupId: oak.groupId }));
        expect(detail.members.find((member) => member.contactId === ana)?.role).toBe('Leader');
    });

    test('A person can be in more than one group @card:GRP-004', { tag: '@api' }, async ({ asPersona, orgApi }) => {
        // Tags: @card:GRP-004 @api @ui @op:Groups.addMembers
        const casey = await asPersona('Casey Coordinator');
        // And "Ana Ruiz" is a member of "Rivera Family", and a Volunteer Group "Oak Street Neighbors"
        const ana = await person(casey.api, 'Ana Ruiz', { birthdate: yearsAgo(30) });
        const rivera = await saveGroup(
            casey,
            `Rivera Family ${RUN}`,
            'Family',
            await person(casey.api, 'Maria Rivera')
        );
        await addMembers(casey, rivera.groupId, [
            { contactId: ana, role: 'Member', firstName: 'Ana', lastName: 'Ruiz' }
        ]);
        const oak = await saveGroup(casey, `Oak Street Neighbors ${RUN}`, 'Community Group');
        // When the coordinator opens "Oak Street Neighbors", adds Ana, and saves
        await addMembers(casey, oak.groupId, [{ contactId: ana, role: 'Member', firstName: 'Ana', lastName: 'Ruiz' }]);
        // Then Ana has two Group Member records, one in each group
        expect((await membersOf(orgApi, oak.groupId)).filter((row) => row.PW_Contact__c === ana)).toHaveLength(1);
        // And "Rivera Family" still lists Ana
        const detail = await ok<GroupDetail>(await staff(casey, 'getGroup', { groupId: rivera.groupId }));
        expect(detail.members.map((member) => member.contactId)).toContain(ana);
    });

    test(
        'The groups screen explains why a minor cannot be added @card:GRP-004',
        { tag: '@api' },
        async ({ asPersona, orgApi }) => {
            // Tags: @card:GRP-004 @api @ui @op:Groups.addMembers @negative
            const casey = await asPersona('Casey Coordinator');
            // And a Volunteer Group "Northside High Key Club" with no guardian of "Leo Rivera" in it
            const club = await saveGroup(
                casey,
                `Northside High Key Club ${RUN}`,
                'School',
                await person(casey.api, 'Rosa Diaz')
            );
            const maria = await person(casey.api, 'Maria Rivera', { birthdate: yearsAgo(40) });
            const leo = await person(casey.api, 'Leo Rivera', { birthdate: yearsAgo(15), guardianId: maria });
            // When the coordinator adds Leo, born 15 years ago, as a minor and saves
            const response = await staff(casey, 'addMembers', {
                groupId: club.groupId,
                members: [{ contactId: leo, role: 'Minor', firstName: 'Leo', lastName: 'Rivera' }]
            });
            // Then the answer carries "PW_Error_Grp_Minor_Needs_Guardian" with its plain words, for the step to show
            await expectRefused(response, 400, 'PW_Error_Grp_Minor_Needs_Guardian');
            // And Leo is not added to the group
            expect((await membersOf(orgApi, club.groupId)).map((row) => row.PW_Contact__c)).not.toContain(leo);
        }
    );
});
