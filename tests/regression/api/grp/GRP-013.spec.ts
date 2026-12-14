// Regression script for GRP-013 (API, through the Apex REST resources): Groups service: save a group without a leader.
// Skeleton written by tools/generators/regression from the @card:GRP-013 scenarios in
// score/acceptance/grp.feature; filled in by GRP-010, a test writer other than GRP-013's builder.
// How the Givens are met: see groups.ts beside this file.

import { expect, test } from '../../lib/fixtures.ts';
import { membersOf, person, query, RUN, saveGroup, yearsAgo } from './groups.ts';

test.describe('GRP-013 Groups service: save a group without a leader', () => {
    test('Save a group without a leader @card:GRP-013', { tag: '@api' }, async ({ asPersona, orgApi }) => {
        // Tags: @card:GRP-013 @api @op:Groups.saveGroup
        const casey = await asPersona('Casey Coordinator');
        // And an adult volunteer "Maria Rivera"
        const maria = await person(casey.api, 'Maria Rivera', { birthdate: yearsAgo(40) });
        const name = `Book Club ${RUN}`;
        // When the coordinator saves a group named "Book Club" of kind "Community Group" with no leader
        const view = await saveGroup(casey, name, 'Community Group');
        // Then a Volunteer Group "Book Club" exists with a blank Leader and no Group Member records
        const [group] = await query<{ PW_Leader__c: string | null }>(
            orgApi,
            `SELECT PW_Leader__c FROM PW_Volunteer_Group__c WHERE Id = '${view.groupId}'`
        );
        expect(group.PW_Leader__c ?? null).toBeNull();
        expect(await membersOf(orgApi, view.groupId)).toEqual([]);
        // And the answer has a blank leaderName and memberCount 0
        expect(view.leaderName ?? '').toBe('');
        expect(view.memberCount).toBe(0);
        // And saving "Book Club" again with Maria as the leader adds her as a Group Member with Member Type "Leader"
        const again = await saveGroup(casey, name, 'Community Group', maria, { groupId: view.groupId });
        expect(again).toMatchObject({ groupId: view.groupId, leaderName: 'Maria Rivera', memberCount: 1 });
        const members = await membersOf(orgApi, view.groupId);
        expect(members.map((row) => [row.PW_Contact__c, row.PW_Member_Type__c])).toEqual([[maria, 'Leader']]);
    });
});
