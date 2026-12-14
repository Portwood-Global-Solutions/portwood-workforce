// Regression script for GRP-007 (API, through the Apex REST resources): Sign up your group or family.
// Skeleton written by tools/generators/regression from the @card:GRP-007 scenarios in
// score/acceptance/grp.feature; filled in by GRP-010. The API half of each scenario: the portal
// calls the My group page makes, through the real portal site. The page itself is not built yet, so
// its UI script keeps its fixme. See groups.ts beside this file.
//
// Email: "A leader asks for a team day" posts the real public form once (one email to example.com).

import { expect, test } from '../../lib/fixtures.ts';
import { portalSession } from '../../lib/portalSession.ts';
import {
    count,
    daysFromToday,
    expectRefused,
    addMembers,
    membersOf,
    ok,
    person,
    query,
    RUN,
    saveGroup,
    yearsAgo,
    type GroupDetail,
    type MemberView
} from './groups.ts';

test.describe('GRP-007 Sign up your group or family', () => {
    test('A leader adds a family member @card:GRP-007', { tag: '@api' }, async ({ asPersona, guest, orgApi }) => {
        // Tags: @card:GRP-007 @api @ui @op:Groups.getMyGroup @op:Groups.addMyGroupMembers @guest
        const casey = await asPersona('Casey Coordinator');
        // Given a Volunteer Group "Rivera Family" led by "Maria Rivera", and Maria is signed in to the portal
        const maria = await person(casey.api, 'Maria Rivera', { birthdate: yearsAgo(40) });
        const rivera = await saveGroup(casey, 'Rivera Family', 'Family', maria);
        const session = await portalSession(guest, maria);
        await ok<GroupDetail>(await session.post('groups/getMyGroup'));
        const lastName = `Rivera ${RUN}`;
        // When Maria enters "Leo Rivera" born 15 years ago as a minor, and saves
        const [leo] = await ok<MemberView[]>(
            await session.post('groups/addMyGroupMembers', {
                members: [{ firstName: 'Leo', lastName, birthdate: yearsAgo(15), role: 'Minor' }]
            })
        );
        // Then the page lists Leo as a minor whose waiver is not signed yet
        const page = await ok<GroupDetail>(await session.post('groups/getMyGroup'));
        expect(page.members.find((member) => member.contactId === leo.contactId)).toMatchObject({
            minor: true,
            waiverCurrent: false
        });
        // And a Contact "Leo Rivera" with Guardian Maria and a Group Member record with Member Type "Minor" exist
        const [contact] = await query<{ PW_Guardian__c: string }>(
            orgApi,
            `SELECT PW_Guardian__c FROM Contact WHERE Id = '${leo.contactId}'`
        );
        expect(contact.PW_Guardian__c).toBe(maria);
        expect(
            (await membersOf(orgApi, rivera.groupId)).find((row) => row.PW_Contact__c === leo.contactId)
                ?.PW_Member_Type__c
        ).toBe('Minor');
    });

    test(
        'A leader asks for a team day for 12 people @card:GRP-007',
        { tag: '@api' },
        async ({ asPersona, guest, orgApi }) => {
            // Tags: @card:GRP-007 @api @ui @op:Groups.requestTeamDay @guest @public
            const casey = await asPersona('Casey Coordinator');
            // Given a Volunteer Group "Acme Logistics Team" of Group Type "Company Team" led by "Pat Morgan", signed in
            const pat = await person(casey.api, 'Pat Morgan', { birthdate: yearsAgo(45) });
            await saveGroup(casey, `Acme Logistics Team ${RUN}`, 'Company Team', pat);
            await portalSession(guest, pat);
            const acme = `Acme Logistics ${RUN} portal`;
            // When Pat sends the team day form for "Acme Logistics", 12 people, 30 to 37 days from today, with no session field
            const answer = await ok<{ accepted: boolean; messageKey: string }>(
                await guest.post('groups/requestTeamDay', {
                    request: {
                        companyName: acme,
                        contactName: 'Pat Morgan',
                        contactEmail: `pat.portal.${RUN}@example.com`,
                        headcount: 12,
                        earliestDate: daysFromToday(30),
                        latestDate: daysFromToday(37)
                    }
                })
            );
            // Then the page thanks Pat (accepted, with a thank-you messageKey)
            expect(answer.accepted).toBe(true);
            expect(answer.messageKey).toBeTruthy();
            // And a Team Day Request for "Acme Logistics" with Headcount 12 and Status "New" exists
            expect(
                await count(
                    orgApi,
                    `SELECT Id FROM PW_Team_Day_Request__c WHERE PW_Company_Name__c = '${acme}' AND PW_Headcount__c = 12 AND PW_Status__c = 'New'`
                )
            ).toBe(1);
        }
    );

    test(
        'A member who is not a leader cannot add people @card:GRP-007',
        { tag: '@api' },
        async ({ asPersona, guest }) => {
            // Tags: @card:GRP-007 @api @ui @op:Groups.getMyGroup @guest @negative
            const casey = await asPersona('Casey Coordinator');
            // Given a Volunteer Group "Rivera Family" led by "Maria Rivera" with member "Carlos Rivera", and Carlos signed in
            const rivera = await saveGroup(casey, 'Rivera Family', 'Family', await person(casey.api, 'Maria Rivera'));
            const carlos = await person(casey.api, 'Carlos Rivera', { birthdate: yearsAgo(42) });
            await addMembers(casey, rivera.groupId, [
                { contactId: carlos, role: 'Member', firstName: 'Carlos', lastName: 'Rivera' }
            ]);
            const session = await portalSession(guest, carlos);
            // When Carlos clicks My group, then the answer carries "PW_Error_Grp_Not_Leader" in plain words
            await expectRefused(await session.post('groups/getMyGroup'), 400, 'PW_Error_Grp_Not_Leader');
            // And adding people is refused the same way
            await expectRefused(
                await session.post('groups/addMyGroupMembers', {
                    members: [{ firstName: 'Nope', lastName: `X ${RUN}`, role: 'Member' }]
                }),
                400,
                'PW_Error_Grp_Not_Leader'
            );
        }
    );

    test(
        'The my group page explains that a child under 13 is added as a minor @card:GRP-007',
        { tag: '@api' },
        async ({ asPersona, guest, orgApi }) => {
            // Tags: @card:GRP-007 @api @ui @op:Groups.addMyGroupMembers @guest @negative
            const casey = await asPersona('Casey Coordinator');
            const maria = await person(casey.api, 'Maria Rivera', { birthdate: yearsAgo(40) });
            const rivera = await saveGroup(casey, 'Rivera Family', 'Family', maria);
            const session = await portalSession(guest, maria);
            const sofia = `sofia.${RUN}@example.org`;
            // When Maria adds "Sofia Rivera" born 10 years ago as a member with an email address
            const response = await session.post('groups/addMyGroupMembers', {
                members: [
                    { firstName: 'Sofia', lastName: 'Rivera', email: sofia, birthdate: yearsAgo(10), role: 'Member' }
                ]
            });
            // Then the answer carries "PW_Error_Grp_Too_Young" in plain words, and Sofia is not added
            await expectRefused(response, 400, 'PW_Error_Grp_Too_Young');
            expect(await count(orgApi, `SELECT Id FROM Contact WHERE Email = '${sofia}'`)).toBe(0);
            expect(await membersOf(orgApi, rivera.groupId)).toHaveLength(1);
        }
    );
});
