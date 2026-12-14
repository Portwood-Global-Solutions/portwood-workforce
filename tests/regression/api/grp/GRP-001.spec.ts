// Regression script for GRP-001 (API, through the Apex REST resources): Groups service: groups.
// Skeleton written by tools/generators/regression from the @card:GRP-001 scenarios in
// score/acceptance/grp.feature; filled in by GRP-010, a test writer other than GRP-001's builder.
// How the Givens are met: see groups.ts beside this file.
//
// A21 note: two scenarios here say an Id outside the leader's scope is refused with
// PW_Error_Not_Authorized and status 400. A21 (and GRP-001's guest test plan) changed that: a record
// outside the person's scope answers PW_Error_Not_Found (404), and Not_Authorized (401) is only for a
// failed session, because the portal signs people out on it. These scripts check A21.

import { expect, test } from '../../lib/fixtures.ts';
import { portalSession } from '../../lib/portalSession.ts';
import {
    addMembers,
    apexRolledBack,
    badSessions,
    count,
    currentWaiver,
    expectRefused,
    expectStaffRefused,
    expectWithin,
    identityApex,
    measured,
    membersOf,
    ok,
    person,
    query,
    remove,
    RUN,
    saveGroup,
    staff,
    yearsAgo,
    type Budget,
    type GroupDetail,
    type MemberView
} from './groups.ts';

test.describe('GRP-001 Groups service: groups', () => {
    test('Save a group or household @card:GRP-001', { tag: '@api' }, async ({ asPersona, orgApi }) => {
        // Tags: @card:GRP-001 @api @op:Groups.saveGroup
        // Given a coordinator
        const casey = await asPersona('Casey Coordinator');
        // And an adult volunteer "Maria Rivera" with no group
        const maria = await person(casey.api, 'Maria Rivera', { birthdate: yearsAgo(40) });
        // When the coordinator saves a group named "Rivera Family" of kind "Family" with Maria as the leader
        const view = await saveGroup(casey, 'Rivera Family', 'Family', maria);
        // Then a Volunteer Group "Rivera Family" exists with Group Type "Family", Leader Maria, and Active checked
        const [group] = await query<Record<string, unknown>>(
            orgApi,
            `SELECT Name, PW_Group_Type__c, PW_Leader__c, PW_Active__c FROM PW_Volunteer_Group__c WHERE Id = '${view.groupId}'`
        );
        expect(group).toMatchObject({
            Name: 'Rivera Family',
            PW_Group_Type__c: 'Family',
            PW_Leader__c: maria,
            PW_Active__c: true
        });
        // And Maria has a Group Member record in it with Member Type "Leader" and Joined On today
        const members = await membersOf(orgApi, view.groupId);
        expect(members).toHaveLength(1);
        expect(members[0]).toMatchObject({ PW_Contact__c: maria, PW_Member_Type__c: 'Leader' });
        // "today" is the org's day, which can differ from the runner's
        expect(
            await count(
                orgApi,
                `SELECT Id FROM PW_Group_Member__c WHERE Id = '${members[0].Id}' AND PW_Joined_On__c = TODAY`
            )
        ).toBe(1);
        // And the answer has name "Rivera Family", kind "Family", leaderName "Maria Rivera", and memberCount 1
        expect(view).toMatchObject({
            name: 'Rivera Family',
            kind: 'Family',
            leaderName: 'Maria Rivera',
            memberCount: 1
        });
        // And the call stays within 3 SOQL queries and 2 DML statements
        const used = await apexRolledBack<Budget>(
            [
                `Contact maria = new Contact(FirstName = 'Maria', LastName = 'Rivera ${RUN}', Birthdate = Date.today().addYears(-40));`,
                'Database.DMLOptions dupes = new Database.DMLOptions(); dupes.DuplicateRuleHeader.allowSave = true;',
                'Database.insert(maria, dupes);',
                "PW_GroupDraftDto draft = new PW_GroupDraftDto(); draft.name = 'Rivera Family'; draft.kind = 'Family'; draft.leaderContactId = maria.Id;",
                measured('PW_GroupsServices.groups().saveGroup(draft);')
            ].join('\n')
        );
        expectWithin(used, { soql: 3, dml: 2, cpu: 500 });
    });

    test(
        'Save group is refused when the group has no name @card:GRP-001',
        { tag: '@api' },
        async ({ asPersona, orgApi }) => {
            // Tags: @card:GRP-001 @api @op:Groups.saveGroup @negative
            const casey = await asPersona('Casey Coordinator');
            const maria = await person(casey.api, 'Maria Rivera', { birthdate: yearsAgo(40) });
            // When the coordinator saves a group with a blank name, kind "Family", and Maria as the leader
            const response = await staff(casey, 'saveGroup', {
                draft: { name: '  ', kind: 'Family', leaderContactId: maria }
            });
            // Then the call is refused with "PW_Error_Validation"
            await expectRefused(response, 400, 'PW_Error_Validation');
            // And no Volunteer Group is created
            expect(await count(orgApi, `SELECT Id FROM PW_Volunteer_Group__c WHERE PW_Leader__c = '${maria}'`)).toBe(0);
        }
    );

    test(
        'A user with no Portwood permission set cannot save or see groups @card:GRP-001',
        { tag: '@api' },
        async ({ asPersona, orgApi }) => {
            // Tags: @card:GRP-001 @api @op:Groups.saveGroup @negative @security
            // Given a user with none of the Admin, Coordinator, or ChapterCoordinator permission set groups
            const una = await asPersona('Una Unlisted');
            // And a Volunteer Group "Chen Family" made by the factory
            const casey = await asPersona('Casey Coordinator');
            await saveGroup(casey, 'Chen Family', 'Family');
            const name = `Oak Street Neighbors ${RUN}`;
            // When that user saves a group named "Oak Street Neighbors" of kind "Community Group"
            const response = await staff(una, 'saveGroup', { draft: { name, kind: 'Community Group' } });
            // Then the call is refused with "PW_Error_Not_Authorized" before the service runs
            await expectStaffRefused(response);
            // And no Volunteer Group "Oak Street Neighbors" is created
            expect(await count(orgApi, `SELECT Id FROM PW_Volunteer_Group__c WHERE Name = '${name}'`)).toBe(0);
            // And a query for Volunteer Groups run as that user returns no rows
            const answer = await una.api.request.get(`/services/data/v${una.api.apiVersion}/query`, {
                params: { q: 'SELECT Id FROM PW_Volunteer_Group__c LIMIT 5' }
            });
            const text = await answer.text();
            if (answer.status() === 200) {
                expect((JSON.parse(text) as { totalSize: number }).totalSize).toBe(0);
            } else {
                // The object is not visible to the user at all.
                expect(answer.status(), text.slice(0, 200)).toBe(400);
            }
        }
    );

    test(
        'Staff add people to a group (the Add to Group quick action) @card:GRP-001',
        { tag: '@api' },
        async ({ asPersona, orgApi }) => {
            // Tags: @card:GRP-001 @api @op:Groups.addMembers
            const casey = await asPersona('Casey Coordinator');
            // And a Volunteer Group "Acme Logistics Team" of Group Type "Company Team" led by "Pat Morgan"
            const pat = await person(casey.api, 'Pat Morgan', { birthdate: yearsAgo(45) });
            const acme = await saveGroup(casey, 'Acme Logistics Team', 'Company Team', pat);
            // And an existing volunteer "Ana Ruiz" who is not in the group
            const ana = await person(casey.api, 'Ana Ruiz', { birthdate: yearsAgo(30) });
            const benEmail = `ben.cole.${RUN}@example.org`;
            // When the coordinator adds two members: Ana by her Contact, and a new person "Ben Cole"
            const answer = await addMembers(casey, acme.groupId, [
                { contactId: ana, firstName: 'Ana', lastName: 'Ruiz', role: 'Member' },
                { firstName: 'Ben', lastName: 'Cole', email: benEmail, role: 'Member' }
            ]);
            // Then a new Contact "Ben Cole" exists with Email "ben.cole@example.org"
            const bens = await query<{ Id: string; Name: string }>(
                orgApi,
                `SELECT Id, Name FROM Contact WHERE Email = '${benEmail}'`
            );
            expect(bens).toHaveLength(1);
            expect(bens[0].Name).toBe('Ben Cole');
            // And Ana and Ben each have a Group Member record in the group with Member Type "Member"
            const members = await membersOf(orgApi, acme.groupId);
            for (const contactId of [ana, bens[0].Id]) {
                expect(
                    members.filter((row) => row.PW_Contact__c === contactId).map((row) => row.PW_Member_Type__c)
                ).toEqual(['Member']);
            }
            // And no second Contact named "Ana Ruiz" is created
            const anaEmail = (
                await query<{ Email: string }>(orgApi, `SELECT Email FROM Contact WHERE Id = '${ana}'`)
            )[0].Email;
            expect(await count(orgApi, `SELECT Id FROM Contact WHERE Email = '${anaEmail}'`)).toBe(1);
            // And the answer lists 2 members, each with minor false
            expect(answer).toHaveLength(2);
            expect(answer.map((row) => row.minor)).toEqual([false, false]);
            // And the call stays within 4 SOQL queries and 2 DML statements (A36: 8 and 4 with the household step)
            const used = await apexRolledBack<Budget>(
                [
                    `Id groupId = '${acme.groupId}';`,
                    `Id anaId = '${ana}';`,
                    "PW_MemberInputDto a = new PW_MemberInputDto(); a.contactId = anaId; a.firstName = 'Ana'; a.lastName = 'Ruiz'; a.role = 'Member';",
                    `PW_MemberInputDto b = new PW_MemberInputDto(); b.firstName = 'Bo'; b.lastName = 'Cole'; b.email = 'bo.${RUN}@example.org'; b.role = 'Member';`,
                    measured('PW_GroupsServices.groups().addMembers(groupId, new List<PW_MemberInputDto>{ a, b });')
                ].join('\n')
            );
            expectWithin(used, { soql: 8, dml: 4, cpu: 1500 });
        }
    );

    test(
        'Add members is refused: A minor needs a parent or guardian in the group @card:GRP-001',
        { tag: '@api' },
        async ({ asPersona, orgApi }) => {
            // Tags: @card:GRP-001 @api @op:Groups.addMembers @negative
            const casey = await asPersona('Casey Coordinator');
            // And a Volunteer Group "Northside High Key Club" of Group Type "School" led by teacher "Rosa Diaz"
            const rosa = await person(casey.api, 'Rosa Diaz', { birthdate: yearsAgo(38) });
            const club = await saveGroup(casey, 'Northside High Key Club', 'School', rosa);
            // And Portwood Settings has Age Needing a Guardian 18 (the shipped default)
            // And a volunteer "Leo Rivera" born 15 years ago whose Guardian is "Maria Rivera", not in the group
            const maria = await person(casey.api, 'Maria Rivera', { birthdate: yearsAgo(40) });
            const leo = await person(casey.api, 'Leo Rivera', { birthdate: yearsAgo(15), guardianId: maria });
            // When the coordinator adds Leo to the group with role "Minor"
            const response = await staff(casey, 'addMembers', {
                groupId: club.groupId,
                members: [{ contactId: leo, firstName: 'Leo', lastName: 'Rivera', role: 'Minor' }]
            });
            // Then the call is refused with "PW_Error_Grp_Minor_Needs_Guardian"
            await expectRefused(response, 400, 'PW_Error_Grp_Minor_Needs_Guardian');
            // And Leo has no Group Member record in the group
            expect((await membersOf(orgApi, club.groupId)).map((row) => row.PW_Contact__c)).toEqual([rosa]);
        }
    );

    test('Staff add 100 people to a company team in one call @card:GRP-001', { tag: '@api' }, async () => {
        // Tags: @card:GRP-001 @api @op:Groups.addMembers @bulk
        // Run as the admin and rolled back: 100 volunteers made for the call, then the call measured.
        const result = await apexRolledBack<Budget & { members: number; answered: number }>(
            [
                `Contact lead = new Contact(FirstName = 'Harbor', LastName = 'Lead ${RUN}', Birthdate = Date.today().addYears(-40));`,
                'Database.DMLOptions dupes = new Database.DMLOptions(); dupes.DuplicateRuleHeader.allowSave = true;',
                'Database.insert(lead, dupes);',
                "PW_GroupDraftDto draft = new PW_GroupDraftDto(); draft.name = 'Harbor Credit Union Crew'; draft.kind = 'Company Team'; draft.leaderContactId = lead.Id;",
                'Id groupId = PW_GroupsServices.groups().saveGroup(draft).groupId;',
                'List<Contact> people = new List<Contact>();',
                `for (Integer i = 0; i < 100; i++) { people.add(new Contact(FirstName = 'Crew', LastName = 'Member ' + i + ' ${RUN}', Birthdate = Date.today().addYears(-30))); }`,
                'Database.insert(people, dupes);',
                'List<PW_MemberInputDto> inputs = new List<PW_MemberInputDto>();',
                "for (Contact c : people) { PW_MemberInputDto m = new PW_MemberInputDto(); m.contactId = c.Id; m.firstName = c.FirstName; m.lastName = c.LastName; m.role = 'Member'; inputs.add(m); }",
                'List<PW_GroupMemberViewDto> answer;',
                measured('answer = PW_GroupsServices.groups().addMembers(groupId, inputs);'),
                "out.put('answered', answer.size());",
                "out.put('members', [SELECT COUNT() FROM PW_Group_Member__c WHERE PW_Volunteer_Group__c = :groupId]);"
            ].join('\n')
        );
        // Then the group has 101 Group Member records, counting its leader
        expect(result.members).toBe(101);
        // And the answer lists 100 members
        expect(result.answered).toBe(100);
        // And the call stays within 4 SOQL queries, 2 DML statements, and 1500 ms of CPU
        expectWithin(result, { soql: 4, dml: 2, cpu: 1500 });
    });

    test(
        'The group or household the signed-in volunteer leads, with members @card:GRP-001',
        { tag: '@api' },
        async ({ asPersona, guest, orgApi }) => {
            // Tags: @card:GRP-001 @api @op:Groups.getMyGroup @guest
            const casey = await asPersona('Casey Coordinator');
            // Given a Volunteer Group "Rivera Family" of Group Type "Family" led by "Maria Rivera"
            const maria = await person(casey.api, 'Maria Rivera', { birthdate: yearsAgo(40) });
            const rivera = await saveGroup(casey, 'Rivera Family', 'Family', maria);
            // And its members are Maria (Leader), "Carlos Rivera" (Member), and "Leo Rivera" (Minor, Guardian Maria)
            const carlos = await person(casey.api, 'Carlos Rivera', { birthdate: yearsAgo(42) });
            const leo = await person(casey.api, 'Leo Rivera', { birthdate: yearsAgo(15), guardianId: maria });
            await addMembers(casey, rivera.groupId, [
                { contactId: carlos, firstName: 'Carlos', lastName: 'Rivera', role: 'Member' },
                { contactId: leo, firstName: 'Leo', lastName: 'Rivera', role: 'Minor' }
            ]);
            // And Leo has no current Waiver Signature and Carlos has one that is current
            await currentWaiver(orgApi, carlos);
            // And another group, "Chen Family", that Maria is not in
            const wei = await person(casey.api, 'Wei Chen', { birthdate: yearsAgo(41) });
            const chen = await saveGroup(casey, 'Chen Family', 'Family', wei);
            // And Maria is signed in to the portal
            const session = await portalSession(guest, maria);
            // When Maria opens her group
            const answer = await ok<GroupDetail>(await session.post('groups/getMyGroup'));
            // Then the answer's details have name "Rivera Family", kind "Family", leaderName "Maria Rivera", and memberCount 3
            expect(answer.details).toMatchObject({
                groupId: rivera.groupId,
                name: 'Rivera Family',
                kind: 'Family',
                leaderName: 'Maria Rivera',
                memberCount: 3
            });
            // And the answer lists 3 members: Leo with role "Minor", minor true, and waiverCurrent false; Carlos with waiverCurrent true
            expect(answer.members).toHaveLength(3);
            const byContact = new Map(answer.members.map((member) => [member.contactId, member]));
            expect(byContact.get(leo)).toMatchObject({ role: 'Minor', minor: true, waiverCurrent: false });
            expect(byContact.get(carlos)).toMatchObject({ waiverCurrent: true });
            // And no member of "Chen Family" is in the answer
            expect(byContact.has(wei)).toBe(false);
            expect(answer.details.groupId).not.toBe(chen.groupId);
            // And the answer holds only the fields of MyGroup, GroupView, and GroupMemberView
            expect(Object.keys(answer).sort()).toEqual(['details', 'members']);
            for (const key of Object.keys(answer.details)) {
                expect([
                    'groupId',
                    'name',
                    'kind',
                    'leaderName',
                    'memberCount',
                    'hoursThisYear',
                    'accountId'
                ]).toContain(key);
            }
            for (const member of answer.members) {
                for (const key of Object.keys(member)) {
                    expect(['memberId', 'contactId', 'name', 'role', 'minor', 'waiverCurrent']).toContain(key);
                }
            }
        }
    );

    test(
        "Get my group is refused: Only the group's leader can do that @card:GRP-001",
        { tag: '@api' },
        async ({ asPersona, guest }) => {
            // Tags: @card:GRP-001 @api @op:Groups.getMyGroup @guest @negative
            const casey = await asPersona('Casey Coordinator');
            const maria = await person(casey.api, 'Maria Rivera', { birthdate: yearsAgo(40) });
            const rivera = await saveGroup(casey, 'Rivera Family', 'Family', maria);
            // And "Carlos Rivera" is in it with Member Type "Member"
            const carlos = await person(casey.api, 'Carlos Rivera', { birthdate: yearsAgo(42) });
            await addMembers(casey, rivera.groupId, [
                { contactId: carlos, firstName: 'Carlos', lastName: 'Rivera', role: 'Member' }
            ]);
            // And Carlos is signed in to the portal
            const session = await portalSession(guest, carlos);
            // When Carlos opens his group
            const response = await session.post('groups/getMyGroup');
            // Then the call is refused with "PW_Error_Grp_Not_Leader" and status 400, and no member list is returned
            await expectRefused(response, 400, 'PW_Error_Grp_Not_Leader');
        }
    );

    test(
        'A group leader or household manager adds members @card:GRP-001',
        { tag: '@api' },
        async ({ asPersona, guest, orgApi }) => {
            // Tags: @card:GRP-001 @api @op:Groups.addMyGroupMembers @guest
            const casey = await asPersona('Casey Coordinator');
            // Given a Volunteer Group "Rivera Family" of Group Type "Family" led by "Maria Rivera", who Manages Household
            const maria = await person(casey.api, 'Maria Rivera', { birthdate: yearsAgo(40), managesHousehold: true });
            const rivera = await saveGroup(casey, 'Rivera Family', 'Family', maria);
            // And Portwood Settings has Age Needing a Guardian 18 (the shipped default); Maria is signed in
            const session = await portalSession(guest, maria);
            const lastName = `Rivera ${RUN}`;
            // When Maria adds "Leo Rivera", born 15 years ago, with role "Minor"
            const answer = await ok<MemberView[]>(
                await session.post('groups/addMyGroupMembers', {
                    members: [{ firstName: 'Leo', lastName, birthdate: yearsAgo(15), role: 'Minor' }]
                })
            );
            // Then a new Contact "Leo Rivera" exists with Guardian Maria and Is Minor checked
            const leos = await query<{ Id: string; PW_Guardian__c: string; PW_Is_Minor__c: boolean }>(
                orgApi,
                `SELECT Id, PW_Guardian__c, PW_Is_Minor__c FROM Contact WHERE FirstName = 'Leo' AND LastName = '${lastName}'`
            );
            expect(leos).toHaveLength(1);
            expect(leos[0]).toMatchObject({ PW_Guardian__c: maria, PW_Is_Minor__c: true });
            // And Leo has a Group Member record in "Rivera Family" with Member Type "Minor"
            const members = await membersOf(orgApi, rivera.groupId);
            expect(members.find((row) => row.PW_Contact__c === leos[0].Id)?.PW_Member_Type__c).toBe('Minor');
            // And the answer lists Leo with role "Minor", minor true, and waiverCurrent false
            expect(answer).toHaveLength(1);
            expect(answer[0]).toMatchObject({
                contactId: leos[0].Id,
                role: 'Minor',
                minor: true,
                waiverCurrent: false
            });
            // And the call stays within 5 SOQL queries and 3 DML statements (A21: 9 and 5 with the household step)
            const used = await apexRolledBack<Budget>(
                [
                    `PW_MemberInputDto m = new PW_MemberInputDto(); m.firstName = 'Lia'; m.lastName = '${lastName}'; m.birthdate = Date.today().addYears(-15); m.role = 'Minor';`,
                    measured(
                        `PW_GroupsServices.groups().addMyGroupMembers(${identityApex(maria)}, new List<PW_MemberInputDto>{ m });`
                    )
                ].join('\n')
            );
            expectWithin(used, { soql: 9, dml: 5, cpu: 1000 });
        }
    );

    test(
        'Add my group members is refused for a child under 13 added as a member @card:GRP-001',
        { tag: '@api' },
        async ({ asPersona, guest, orgApi }) => {
            // Tags: @card:GRP-001 @api @op:Groups.addMyGroupMembers @guest @negative
            const casey = await asPersona('Casey Coordinator');
            const maria = await person(casey.api, 'Maria Rivera', { birthdate: yearsAgo(40) });
            const rivera = await saveGroup(casey, 'Rivera Family', 'Family', maria);
            const session = await portalSession(guest, maria);
            const sofiaEmail = `sofia.${RUN}@example.org`;
            // When Maria adds "Sofia Rivera", born 10 years ago, with email "sofia@example.org" and role "Member"
            const response = await session.post('groups/addMyGroupMembers', {
                members: [
                    {
                        firstName: 'Sofia',
                        lastName: 'Rivera',
                        email: sofiaEmail,
                        birthdate: yearsAgo(10),
                        role: 'Member'
                    }
                ]
            });
            // Then the call is refused with "PW_Error_Grp_Too_Young" and status 400
            await expectRefused(response, 400, 'PW_Error_Grp_Too_Young');
            // And no Contact "Sofia Rivera" is created
            expect(await count(orgApi, `SELECT Id FROM Contact WHERE Email = '${sofiaEmail}'`)).toBe(0);
            // And no Group Member is created
            expect(await membersOf(orgApi, rivera.groupId)).toHaveLength(1);
        }
    );

    test(
        'A group leader cannot add a person from outside their group by Id @card:GRP-001',
        { tag: '@api' },
        async ({ asPersona, guest, orgApi }) => {
            // Tags: @card:GRP-001 @api @op:Groups.addMyGroupMembers @guest @negative @security
            const casey = await asPersona('Casey Coordinator');
            const maria = await person(casey.api, 'Maria Rivera', { birthdate: yearsAgo(40), managesHousehold: true });
            const rivera = await saveGroup(casey, 'Rivera Family', 'Family', maria);
            // And a volunteer "Ana Ruiz" who is in no group Maria leads
            const ana = await person(casey.api, 'Ana Ruiz', { birthdate: yearsAgo(30) });
            const before = await query<Record<string, unknown>>(
                orgApi,
                `SELECT FirstName, LastName, Email, AccountId, PW_Guardian__c, LastModifiedDate FROM Contact WHERE Id = '${ana}'`
            );
            const session = await portalSession(guest, maria);
            // When Maria adds Ana by her Contact Id with role "Member"
            const response = await session.post('groups/addMyGroupMembers', {
                members: [{ contactId: ana, firstName: 'Ana', lastName: 'Ruiz', role: 'Member' }]
            });
            // Then the call is refused (A21: PW_Error_Not_Found, 404, so Maria stays signed in)
            await expectRefused(response, 404, 'PW_Error_Not_Found');
            // And Ana has no Group Member record in "Rivera Family"
            expect((await membersOf(orgApi, rivera.groupId)).map((row) => row.PW_Contact__c)).toEqual([maria]);
            // And Ana's Contact is unchanged
            const after = await query<Record<string, unknown>>(
                orgApi,
                `SELECT FirstName, LastName, Email, AccountId, PW_Guardian__c, LastModifiedDate FROM Contact WHERE Id = '${ana}'`
            );
            expect(after).toEqual(before);
            // And Maria's session still works
            await ok(await session.post('groups/getMyGroup'));
        }
    );

    test(
        'A group leader adds 20 members in one call @card:GRP-001',
        { tag: '@api' },
        async ({ asPersona, guest, orgApi }) => {
            // Tags: @card:GRP-001 @api @op:Groups.addMyGroupMembers @guest @bulk
            const casey = await asPersona('Casey Coordinator');
            // Given a Volunteer Group "Grace Church Youth" of Group Type "Faith Group" led by "Tom Baker"
            const tom = await person(casey.api, 'Tom Baker', { birthdate: yearsAgo(50) });
            const grace = await saveGroup(casey, 'Grace Church Youth', 'Faith Group', tom);
            // And Tom is signed in to the portal
            const session = await portalSession(guest, tom);
            const lastName = `Member ${RUN}`;
            const members = Array.from({ length: 20 }, (_, i) => ({
                firstName: `Adult${i}`,
                lastName,
                birthdate: yearsAgo(25 + i),
                role: 'Member'
            }));
            // When Tom adds 20 new adult members with role "Member" in one call
            const answer = await ok<MemberView[]>(await session.post('groups/addMyGroupMembers', { members }));
            expect(answer).toHaveLength(20);
            // Then the group has 21 Group Member records, counting Tom
            expect(await membersOf(orgApi, grace.groupId)).toHaveLength(21);
            // And 20 new Contacts exist
            expect(await count(orgApi, `SELECT Id FROM Contact WHERE LastName = '${lastName}'`)).toBe(20);
            // And the call stays within 5 SOQL queries, 3 DML statements, and 1000 ms of CPU (A21: 9 and 5 with households)
            const used = await apexRolledBack<Budget>(
                [
                    'List<PW_MemberInputDto> inputs = new List<PW_MemberInputDto>();',
                    `for (Integer i = 0; i < 20; i++) { PW_MemberInputDto m = new PW_MemberInputDto(); m.firstName = 'More' + i; m.lastName = 'Bulk ${RUN}'; m.birthdate = Date.today().addYears(-30); m.role = 'Member'; inputs.add(m); }`,
                    measured(`PW_GroupsServices.groups().addMyGroupMembers(${identityApex(tom)}, inputs);`)
                ].join('\n')
            );
            expectWithin(used, { soql: 9, dml: 5, cpu: 1000 });
        }
    );

    test(
        'A group leader takes someone out of their group (their Contact stays) @card:GRP-001',
        { tag: '@api' },
        async ({ asPersona, guest, orgApi }) => {
            // Tags: @card:GRP-001 @api @op:Groups.removeMyGroupMember @guest
            const casey = await asPersona('Casey Coordinator');
            const maria = await person(casey.api, 'Maria Rivera', { birthdate: yearsAgo(40) });
            const rivera = await saveGroup(casey, 'Rivera Family', 'Family', maria);
            const carlos = await person(casey.api, 'Carlos Rivera', { birthdate: yearsAgo(42) });
            const [carlosMember] = await addMembers(casey, rivera.groupId, [
                { contactId: carlos, firstName: 'Carlos', lastName: 'Rivera', role: 'Member' }
            ]);
            const before = await query<Record<string, unknown>>(
                orgApi,
                `SELECT Name, Email, LastModifiedDate FROM Contact WHERE Id = '${carlos}'`
            );
            const session = await portalSession(guest, maria);
            // The budget is measured first, rolled back, so the real removal below still has a member to remove
            const used = await apexRolledBack<Budget>(
                measured(
                    `PW_GroupsServices.groups().removeMyGroupMember(${identityApex(maria)}, '${carlosMember.memberId}');`
                )
            );
            // When Maria removes Carlos's Group Member record
            const answer = await ok<GroupDetail>(
                await session.post('groups/removeMyGroupMember', { memberId: carlosMember.memberId })
            );
            // Then Carlos has no Group Member record in "Rivera Family"
            expect((await membersOf(orgApi, rivera.groupId)).map((row) => row.PW_Contact__c)).toEqual([maria]);
            // And Carlos's Contact still exists, unchanged
            expect(
                await query(orgApi, `SELECT Name, Email, LastModifiedDate FROM Contact WHERE Id = '${carlos}'`)
            ).toEqual(before);
            // And the answer is Maria's group with memberCount 1 and no member named Carlos
            expect(answer.details).toMatchObject({ groupId: rivera.groupId, memberCount: 1 });
            expect(answer.members.map((member) => member.contactId)).toEqual([maria]);
            // And the call stays within 4 SOQL queries and 1 DML statement
            expectWithin(used, { soql: 4, dml: 1, cpu: 500 });
        }
    );

    test(
        "A group leader cannot remove a member of someone else's group @card:GRP-001",
        { tag: '@api' },
        async ({ asPersona, guest, orgApi }) => {
            // Tags: @card:GRP-001 @api @op:Groups.removeMyGroupMember @guest @negative @security
            const casey = await asPersona('Casey Coordinator');
            const maria = await person(casey.api, 'Maria Rivera', { birthdate: yearsAgo(40) });
            await saveGroup(casey, 'Rivera Family', 'Family', maria);
            // And a Volunteer Group "Chen Family" led by "Wei Chen" with member "Lin Chen"
            const wei = await person(casey.api, 'Wei Chen', { birthdate: yearsAgo(41) });
            const chen = await saveGroup(casey, 'Chen Family', 'Family', wei);
            const lin = await person(casey.api, 'Lin Chen', { birthdate: yearsAgo(39) });
            const [linMember] = await addMembers(casey, chen.groupId, [
                { contactId: lin, firstName: 'Lin', lastName: 'Chen', role: 'Member' }
            ]);
            const session = await portalSession(guest, maria);
            // When Maria removes Lin's Group Member record from "Chen Family"
            const response = await session.post('groups/removeMyGroupMember', { memberId: linMember.memberId });
            // Then the call is refused (A21: PW_Error_Not_Found, 404, so Maria stays signed in)
            await expectRefused(response, 404, 'PW_Error_Not_Found');
            // And Lin's Group Member record still exists
            expect((await membersOf(orgApi, chen.groupId)).map((row) => row.Id)).toContain(linMember.memberId);
        }
    );

    test(
        'Removing a member who is already gone is refused @card:GRP-001',
        { tag: '@api' },
        async ({ asPersona, guest, orgApi }) => {
            // Tags: @card:GRP-001 @api @op:Groups.removeMyGroupMember @guest @negative
            const casey = await asPersona('Casey Coordinator');
            const maria = await person(casey.api, 'Maria Rivera', { birthdate: yearsAgo(40) });
            const rivera = await saveGroup(casey, 'Rivera Family', 'Family', maria);
            // And a Group Member record for "Carlos Rivera" that was deleted
            const carlos = await person(casey.api, 'Carlos Rivera', { birthdate: yearsAgo(42) });
            const [carlosMember] = await addMembers(casey, rivera.groupId, [
                { contactId: carlos, firstName: 'Carlos', lastName: 'Rivera', role: 'Member' }
            ]);
            await remove(orgApi, 'PW_Group_Member__c', carlosMember.memberId);
            const session = await portalSession(guest, maria);
            // When Maria removes that Group Member record
            const response = await session.post('groups/removeMyGroupMember', { memberId: carlosMember.memberId });
            // Then the call is refused with "PW_Error_Not_Found" and status 404
            await expectRefused(response, 404, 'PW_Error_Not_Found');
        }
    );

    test(
        'Groups groups refuses a missing, expired, or forged session @card:GRP-001',
        { tag: '@api' },
        async ({ asPersona, guest, orgApi }) => {
            // Tags: @card:GRP-001 @api @op:Groups.getMyGroup @op:Groups.addMyGroupMembers @op:Groups.removeMyGroupMember @guest @negative @security
            const casey = await asPersona('Casey Coordinator');
            const maria = await person(casey.api, 'Maria Rivera', { birthdate: yearsAgo(40) });
            const rivera = await saveGroup(casey, 'Rivera Family', 'Family', maria);
            const carlos = await person(casey.api, 'Carlos Rivera', { birthdate: yearsAgo(42) });
            const [carlosMember] = await addMembers(casey, rivera.groupId, [
                { contactId: carlos, firstName: 'Carlos', lastName: 'Rivera', role: 'Member' }
            ]);
            // And Maria has a portal session that has expired, one that was revoked, and one with only the kiosk scope
            const sessions = await badSessions(guest, orgApi, maria);
            const lastName = `Session ${RUN}`;
            const calls: Array<[string, object]> = [
                ['groups/getMyGroup', {}],
                ['groups/addMyGroupMembers', { members: [{ firstName: 'Nope', lastName, role: 'Member' }] }],
                ['groups/removeMyGroupMember', { memberId: carlosMember.memberId }]
            ];
            // When each of getMyGroup, addMyGroupMembers, and removeMyGroupMember is called with each of these sessions
            for (const bad of sessions) {
                for (const [path, body] of calls) {
                    await test.step(`${path} with ${bad.label}`, async () => {
                        // Then every call is refused with "PW_Error_Not_Authorized" and status 401
                        await expectRefused(await bad.post(path, body), 401, 'PW_Error_Not_Authorized');
                    });
                }
            }
            // "No query runs before the refusal" is checked in PW_GuestGroupsResourceTest with Limits.
            // And no Contact or Group Member is created, changed, or deleted
            expect(await count(orgApi, `SELECT Id FROM Contact WHERE LastName = '${lastName}'`)).toBe(0);
            const left = await membersOf(orgApi, rivera.groupId);
            expect(left).toHaveLength(2);
            expect(left.map((row) => row.Id)).toContain(carlosMember.memberId);
        }
    );
});
