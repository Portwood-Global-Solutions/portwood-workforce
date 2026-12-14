// Regression script for GRP-009 (API, through the Apex REST resources): Add members from a group record.
// Skeleton written by tools/generators/regression from the @card:GRP-009 scenarios in
// score/acceptance/grp.feature; filled in by GRP-010. The API half of each scenario: the calls the
// group members card (pwGroupMembers) and the partner report card make, as Casey Coordinator. The
// card itself is driven in tests/regression/ui/grp/GRP-009.spec.ts. See groups.ts beside this file.

import { expect, test } from '../../lib/fixtures.ts';
import {
    addMembers,
    company,
    expectRefused,
    membersOf,
    ok,
    partner,
    person,
    RUN,
    saveGroup,
    staff,
    thisYear,
    yearsAgo,
    type GroupDetail,
    type PartnerRow
} from './groups.ts';

test.describe('GRP-009 Add members from a group record', () => {
    test('A coordinator adds two members @card:GRP-009', { tag: '@api' }, async ({ asPersona, orgApi }) => {
        // Tags: @card:GRP-009 @api @ui @op:Groups.addMembers
        const casey = await asPersona('Casey Coordinator');
        // And a Volunteer Group record "Acme Logistics Team" with no members but its leader
        const acme = await saveGroup(
            casey,
            `Acme Logistics Team ${RUN}`,
            'Company Team',
            await person(casey.api, 'Pat Morgan')
        );
        // And volunteers "Ana Ruiz" and "Ben Cole"
        const ana = await person(casey.api, 'Ana Ruiz', { birthdate: yearsAgo(30) });
        const ben = await person(casey.api, 'Ben Cole', { birthdate: yearsAgo(31) });
        // When the coordinator picks Ana and Ben in the group members card and saves
        await addMembers(casey, acme.groupId, [
            { contactId: ana, role: 'Member', firstName: 'Ana', lastName: 'Ruiz' },
            { contactId: ben, role: 'Member', firstName: 'Ben', lastName: 'Cole' }
        ]);
        // Then the card (getGroup) lists Ana and Ben as members
        const detail = await ok<GroupDetail>(await staff(casey, 'getGroup', { groupId: acme.groupId }));
        expect(
            detail.members
                .filter((member) => member.role === 'Member')
                .map((member) => member.contactId)
                .sort()
        ).toEqual([ana, ben].sort());
        // And each has a Group Member record in the group with Member Type "Member"
        const rows = await membersOf(orgApi, acme.groupId);
        for (const contactId of [ana, ben]) {
            expect(rows.filter((row) => row.PW_Contact__c === contactId).map((row) => row.PW_Member_Type__c)).toEqual([
                'Member'
            ]);
        }
    });

    test('The partner report opens for the company @card:GRP-009', { tag: '@api' }, async ({ asPersona }) => {
        // Tags: @card:GRP-009 @api @ui @op:Groups.getPartnerReport
        const casey = await asPersona('Casey Coordinator');
        // And an Account "Acme Logistics" with Match per Hour 10.00, whose volunteers have 20 Approved hours this year
        const acme = await partner(casey.api, company('Acme Logistics'), 10, [
            [12, 'Approved'],
            [8, 'Approved']
        ]);
        // When the coordinator opens the account record and clicks Partner report in the card
        const rows = await ok<PartnerRow[]>(await staff(casey, 'getPartnerReport', { range: thisYear() }));
        // Then the card shows the "Acme Logistics" row only (the card keeps its own Account's row), with 20 hours and 200.00
        const mine = rows.filter((row) => row.accountId === acme);
        expect(mine).toHaveLength(1);
        expect(mine[0]).toMatchObject({ companyName: company('Acme Logistics'), hours: 20, matchingAmount: 200 });
    });

    test(
        'A member already in the group is not added twice @card:GRP-009',
        { tag: '@api' },
        async ({ asPersona, orgApi }) => {
            // Tags: @card:GRP-009 @api @ui @op:Groups.addMembers
            const casey = await asPersona('Casey Coordinator');
            // And "Ana Ruiz" is already a member of "Acme Logistics Team"
            const acme = await saveGroup(
                casey,
                `Acme Logistics Team ${RUN}`,
                'Company Team',
                await person(casey.api, 'Pat Morgan')
            );
            const ana = await person(casey.api, 'Ana Ruiz', { birthdate: yearsAgo(30) });
            await addMembers(casey, acme.groupId, [
                { contactId: ana, role: 'Member', firstName: 'Ana', lastName: 'Ruiz' }
            ]);
            // When the coordinator adds Ana to the group again
            const answer = await addMembers(casey, acme.groupId, [
                { contactId: ana, role: 'Member', firstName: 'Ana', lastName: 'Ruiz' }
            ]);
            // Then Ana still has exactly one Group Member record in the group
            expect((await membersOf(orgApi, acme.groupId)).filter((row) => row.PW_Contact__c === ana)).toHaveLength(1);
            // And the card lists Ana once
            expect(answer.filter((member) => member.contactId === ana)).toHaveLength(1);
            const detail = await ok<GroupDetail>(await staff(casey, 'getGroup', { groupId: acme.groupId }));
            expect(detail.members.filter((member) => member.contactId === ana)).toHaveLength(1);
        }
    );

    test(
        'The group members card explains why a minor cannot be added @card:GRP-009',
        { tag: '@api' },
        async ({ asPersona, orgApi }) => {
            // Tags: @card:GRP-009 @api @ui @op:Groups.addMembers @negative
            const casey = await asPersona('Casey Coordinator');
            // And a Volunteer Group record "Northside High Key Club" with no guardian of "Leo Rivera" in it
            const club = await saveGroup(
                casey,
                `Northside High Key Club ${RUN}`,
                'School',
                await person(casey.api, 'Rosa Diaz')
            );
            const leo = await person(casey.api, 'Leo Rivera', {
                birthdate: yearsAgo(15),
                guardianId: await person(casey.api, 'Maria Rivera', { birthdate: yearsAgo(40) })
            });
            // When the coordinator adds Leo as a minor from the group members card
            const response = await staff(casey, 'addMembers', {
                groupId: club.groupId,
                members: [{ contactId: leo, role: 'Minor', firstName: 'Leo', lastName: 'Rivera' }]
            });
            // Then the answer carries "PW_Error_Grp_Minor_Needs_Guardian" in plain words, and Leo is not added
            await expectRefused(response, 400, 'PW_Error_Grp_Minor_Needs_Guardian');
            expect((await membersOf(orgApi, club.groupId)).map((row) => row.PW_Contact__c)).not.toContain(leo);
        }
    );
});
