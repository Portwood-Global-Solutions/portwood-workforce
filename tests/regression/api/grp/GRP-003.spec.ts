// Regression script for GRP-003 (API, through the Apex REST resources): Groups service: requirements.
// Skeleton written by tools/generators/regression from the @card:GRP-003 scenarios in
// score/acceptance/grp.feature; filled in by GRP-010, a test writer other than GRP-003's builder.
// How the Givens are met: see groups.ts beside this file. Requirements are saved through
// saveServiceRequirement as Casey Coordinator; their Time Entries are saved by the admin.
//
// "A document provider is installed": the shipped Portwood Settings name PW_PdfDocumentProvider
// (PLT-009). Until that class is in the package, the scenarios that need a provider fail here, on
// purpose: a fresh org has no way to make a letter.

import { expect, test } from '../../lib/fixtures.ts';
import { portalSession } from '../../lib/portalSession.ts';
import {
    apexRolledBack,
    badSessions,
    count,
    daysFromToday,
    expectRefused,
    expectStaffRefused,
    expectWithin,
    hours,
    identityApex,
    measured,
    ok,
    person,
    query,
    remove,
    requirement,
    RUN,
    staff,
    update,
    type Budget,
    type RequirementView
} from './groups.ts';
import type { OrgApi } from '../../../journeys/lib/org-auth.ts';

async function lettersOn(admin: OrgApi, requirementId: string): Promise<number> {
    return count(admin, `SELECT Id FROM ContentVersion WHERE FirstPublishLocationId = '${requirementId}'`);
}

test.describe('GRP-003 Groups service: requirements', () => {
    test(
        'Track court, school, or scholarship hours against a target @card:GRP-003',
        { tag: '@api' },
        async ({ asPersona, orgApi }) => {
            // Tags: @card:GRP-003 @api @op:Groups.saveServiceRequirement
            const casey = await asPersona('Casey Coordinator');
            // And a volunteer "Jordan Lee" with no Service Requirement
            const jordan = await person(casey.api, 'Jordan Lee');
            // When the coordinator saves a "School" requirement for Jordan of 40 hours due 60 days from today, with supervisor "Ms. Grant"
            const answer = await ok<RequirementView>(
                await staff(casey, 'saveServiceRequirement', {
                    draft: {
                        contactId: jordan,
                        kind: 'School',
                        targetHours: 40,
                        dueDate: daysFromToday(60),
                        supervisorName: 'Ms. Grant',
                        supervisorEmail: 'grant@school.example.org'
                    }
                })
            );
            // Then a Service Requirement exists for Jordan with Type "School", Target Hours 40, the Due Date, Supervisor Name, and Status "Active"
            const rows = await query<Record<string, unknown>>(
                orgApi,
                'SELECT PW_Requirement_Type__c, PW_Target_Hours__c, PW_Due_Date__c, PW_Supervisor_Name__c, PW_Supervisor_Email__c, PW_Status__c ' +
                    `FROM PW_Service_Requirement__c WHERE PW_Contact__c = '${jordan}'`
            );
            expect(rows).toEqual([
                expect.objectContaining({
                    PW_Requirement_Type__c: 'School',
                    PW_Target_Hours__c: 40,
                    PW_Due_Date__c: daysFromToday(60),
                    PW_Supervisor_Name__c: 'Ms. Grant',
                    PW_Supervisor_Email__c: 'grant@school.example.org',
                    PW_Status__c: 'Active'
                })
            ]);
            // And the answer has contactName "Jordan Lee", kind "School", targetHours 40, hoursDone 0, status "Active",
            // pace "On Track", letterReady false, and no letter
            expect(answer).toMatchObject({
                contactName: 'Jordan Lee',
                kind: 'School',
                targetHours: 40,
                hoursDone: 0,
                status: 'Active',
                pace: 'On Track',
                letterReady: false
            });
            expect(answer.letter ?? null).toBeNull();
            // And the call stays within 3 SOQL queries and 1 DML statement
            const used = await apexRolledBack<Budget>(
                [
                    `PW_ServiceRequirementDraftDto d = new PW_ServiceRequirementDraftDto(); d.contactId = '${jordan}'; d.kind = 'Court Ordered'; d.targetHours = 10; d.dueDate = Date.today().addDays(30);`,
                    measured('PW_GroupsServices.requirements().saveServiceRequirement(d);')
                ].join('\n')
            );
            expectWithin(used, { soql: 3, dml: 1, cpu: 500 });
        }
    );

    test(
        'Save service requirement is refused with a target of zero hours @card:GRP-003',
        { tag: '@api' },
        async ({ asPersona, orgApi }) => {
            // Tags: @card:GRP-003 @api @op:Groups.saveServiceRequirement @negative
            const casey = await asPersona('Casey Coordinator');
            const jordan = await person(casey.api, 'Jordan Lee');
            // When the coordinator saves a "Court Ordered" requirement for Jordan of 0 hours due 30 days from today
            const response = await staff(casey, 'saveServiceRequirement', {
                draft: { contactId: jordan, kind: 'Court Ordered', targetHours: 0, dueDate: daysFromToday(30) }
            });
            // Then the call is refused with "PW_Error_Validation"
            await expectRefused(response, 400, 'PW_Error_Validation');
            // And no Service Requirement is created
            expect(
                await count(orgApi, `SELECT Id FROM PW_Service_Requirement__c WHERE PW_Contact__c = '${jordan}'`)
            ).toBe(0);
        }
    );

    test(
        'A user with no Portwood permission set cannot save a service requirement @card:GRP-003',
        { tag: '@api' },
        async ({ asPersona, orgApi }) => {
            // Tags: @card:GRP-003 @api @op:Groups.saveServiceRequirement @negative @security
            const una = await asPersona('Una Unlisted');
            const jordan = await person(orgApi, 'Jordan Lee');
            // When that user saves a "School" requirement for Jordan of 40 hours
            const response = await staff(una, 'saveServiceRequirement', {
                draft: { contactId: jordan, kind: 'School', targetHours: 40, dueDate: daysFromToday(60) }
            });
            // Then the call is refused with "PW_Error_Not_Authorized" before the service runs
            await expectStaffRefused(response);
            // And no Service Requirement is created
            expect(
                await count(orgApi, `SELECT Id FROM PW_Service_Requirement__c WHERE PW_Contact__c = '${jordan}'`)
            ).toBe(0);
        }
    );

    test(
        'Service requirements for volunteers, with progress @card:GRP-003',
        { tag: '@api' },
        async ({ asPersona, orgApi }) => {
            // Tags: @card:GRP-003 @api @op:Groups.listServiceRequirements
            const casey = await asPersona('Casey Coordinator');
            // And "Jordan Lee" has a "School" requirement of 40 hours with Approved 10 and 20 and Pending 5 tied to it
            const jordan = await requirement(casey, await person(casey.api, 'Jordan Lee'), 'School', 40);
            await hours(orgApi, jordan, [
                [10, 'Approved'],
                [20, 'Approved'],
                [5, 'Pending']
            ]);
            // And "Sam Patel" has a "Court Ordered" requirement of 20 hours with no hours yet
            const sam = await requirement(casey, await person(casey.api, 'Sam Patel'), 'Court Ordered', 20);
            // When the coordinator lists the service requirements of Jordan and Sam
            const rows = await ok<RequirementView[]>(
                await staff(casey, 'listServiceRequirements', { contactIds: [jordan.contactId, sam.contactId] })
            );
            const byId = new Map(rows.map((row) => [row.requirementId, row]));
            // Then Jordan's row has targetHours 40 and hoursDone 30
            expect(byId.get(jordan.requirementId)).toMatchObject({ targetHours: 40, hoursDone: 30 });
            // And Sam's row has targetHours 20 and hoursDone 0
            expect(byId.get(sam.requirementId)).toMatchObject({ targetHours: 20, hoursDone: 0 });
            // And each row has contactName, kind, dueDate, status, and pace
            for (const row of rows) {
                for (const key of ['contactName', 'kind', 'dueDate', 'status', 'pace']) {
                    expect(row, key).toHaveProperty(key);
                }
            }
        }
    );

    test(
        "A requirement's pace says whether the hours keep up with the time used @card:GRP-003",
        { tag: '@api' },
        async ({ asPersona, orgApi }) => {
            // Tags: @card:GRP-003 @api @op:Groups.listServiceRequirements
            const casey = await asPersona('Casey Coordinator');
            // Ana: a "Scholarship" requirement of 20 hours with no due date and no hours, live through the API
            // (the contract's ServiceRequirementDraft needs a dueDate, so the date is cleared on the record after)
            const ana = await requirement(casey, await person(casey.api, 'Ana Ruiz'), 'Scholarship', 20);
            await update(orgApi, 'PW_Service_Requirement__c', ana.requirementId, { PW_Due_Date__c: null });
            const [anaRow] = await ok<RequirementView[]>(
                await staff(casey, 'listServiceRequirements', { contactIds: [ana.contactId] })
            );
            // Then Ana's pace is "On Track", because there is no due date
            expect(anaRow.pace).toBe('On Track');
            // A live org cannot back-date a record's Created Date, so "made 30 days ago" is shown in rolled-back
            // Apex: the listed requirements of Jordan and Sam, read with their Created Date set 30 days back,
            // turned into the answer the service sends. PW_GroupsRequirementsServiceTest does the same with
            // Test.setCreatedDate.
            const jordan = await requirement(
                casey,
                await person(casey.api, 'Jordan Lee'),
                'School',
                40,
                daysFromToday(30)
            );
            const sam = await requirement(
                casey,
                await person(casey.api, 'Sam Patel'),
                'Court Ordered',
                40,
                daysFromToday(30)
            );
            await hours(orgApi, jordan, [[25, 'Approved']]);
            await hours(orgApi, sam, [[10, 'Approved']]);
            const paces = await apexRolledBack<Record<string, string>>(
                [
                    `List<Id> ids = new List<Id>{ '${jordan.requirementId}', '${sam.requirementId}' };`,
                    'Map<Id, Decimal> done = new Map<Id, Decimal>();',
                    "for (AggregateResult r : [SELECT PW_Service_Requirement__c req, SUM(PW_Hours__c) h FROM PW_Time_Entry__c WHERE PW_Service_Requirement__c IN :ids AND PW_Status__c = 'Approved' GROUP BY PW_Service_Requirement__c]) { done.put((Id) r.get('req'), (Decimal) r.get('h')); }",
                    'for (PW_Service_Requirement__c r : [SELECT Id, PW_Contact__c, PW_Requirement_Type__c, PW_Target_Hours__c, PW_Due_Date__c, PW_Status__c FROM PW_Service_Requirement__c WHERE Id IN :ids]) {',
                    '    Map<String, Object> raw = (Map<String, Object>) JSON.deserializeUntyped(JSON.serialize(r));',
                    "    raw.put('CreatedDate', Datetime.now().addDays(-30));",
                    '    PW_Service_Requirement__c aged = (PW_Service_Requirement__c) JSON.deserialize(JSON.serialize(raw), PW_Service_Requirement__c.class);',
                    '    out.put(r.Id, PW_GroupsRequirementsViews.view(aged, done.get(r.Id), null).pace);',
                    '}'
                ].join('\n')
            );
            // Then Jordan's pace is "On Track", because 25 is at least 40 times 30 / 60
            expect(paces[jordan.requirementId]).toBe('On Track');
            // And Sam's pace is "Behind"
            expect(paces[sam.requirementId]).toBe('Behind');
        }
    );

    test(
        'Listing service requirements for more than 200 people is refused @card:GRP-003',
        { tag: '@api' },
        async ({ asPersona }) => {
            // Tags: @card:GRP-003 @api @op:Groups.listServiceRequirements @negative
            const casey = await asPersona('Casey Coordinator');
            // And 201 volunteers: the refusal comes before any read, so 201 well-formed Contact Ids
            // (one real one repeated with distinct fakes) show it without saving 201 people.
            const real = await person(casey.api, 'Jordan Lee');
            const prefix = real.slice(0, 3);
            const ids = [real, ...Array.from({ length: 200 }, (_, i) => `${prefix}000000${String(100000 + i)}`)];
            // When the coordinator lists the service requirements of all 201
            const response = await staff(casey, 'listServiceRequirements', { contactIds: ids });
            // Then the call is refused with "PW_Error_Too_Many"
            await expectRefused(response, 400, 'PW_Error_Too_Many');
        }
    );

    test('List the service requirements of 200 people in one call @card:GRP-003', { tag: '@api' }, async () => {
        // Tags: @card:GRP-003 @api @op:Groups.listServiceRequirements @bulk
        // Run as the admin and rolled back: 200 people, each with a 40-hour School requirement and two
        // Approved 5-hour Time Entries tied to it, then the call measured.
        const result = await apexRolledBack<Budget & { listed: number; tens: number }>(
            [
                'Database.DMLOptions dupes = new Database.DMLOptions(); dupes.DuplicateRuleHeader.allowSave = true;',
                'List<Contact> people = new List<Contact>();',
                `for (Integer i = 0; i < 200; i++) { people.add(new Contact(FirstName = 'Student', LastName = 'Bulk ' + i + ' ${RUN}')); }`,
                'Database.insert(people, dupes);',
                'List<PW_Service_Requirement__c> reqs = new List<PW_Service_Requirement__c>();',
                "for (Contact c : people) { reqs.add(new PW_Service_Requirement__c(PW_Contact__c = c.Id, PW_Requirement_Type__c = 'School', PW_Target_Hours__c = 40, PW_Due_Date__c = Date.today().addDays(60), PW_Status__c = 'Active')); }",
                'insert reqs;',
                'List<PW_Time_Entry__c> entries = new List<PW_Time_Entry__c>();',
                "for (PW_Service_Requirement__c r : reqs) { for (Integer k = 0; k < 2; k++) { entries.add(new PW_Time_Entry__c(PW_Contact__c = r.PW_Contact__c, PW_Service_Requirement__c = r.Id, PW_Date__c = Date.today().addDays(-1), PW_Hours__c = 5, PW_Status__c = 'Approved')); } }",
                'insert entries;',
                'List<Id> ids = new List<Id>(); for (Contact c : people) { ids.add(c.Id); }',
                'List<PW_ServiceRequirementViewDto> answer;',
                measured('answer = PW_GroupsServices.requirements().listServiceRequirements(ids);'),
                'Integer tens = 0; for (PW_ServiceRequirementViewDto v : answer) { if (v.hoursDone == 10) tens++; }',
                "out.put('listed', answer.size()); out.put('tens', tens);"
            ].join('\n')
        );
        // Then the answer lists 200 rows, each with hoursDone 10
        expect(result.listed).toBe(200);
        expect(result.tens).toBe(200);
        // And the call stays within 3 SOQL queries, 0 DML statements, and 1000 ms of CPU
        expectWithin(result, { soql: 3, dml: 0, cpu: 1000 });
    });

    test(
        "The signed-in volunteer's service requirements and progress @card:GRP-003",
        { tag: '@api' },
        async ({ asPersona, guest, orgApi }) => {
            // Tags: @card:GRP-003 @api @op:Groups.listMyServiceRequirements @guest
            const casey = await asPersona('Casey Coordinator');
            // Given "Jordan Lee" has a "School" requirement of 40 hours with 30 Approved hours tied to it
            const jordan = await requirement(casey, await person(casey.api, 'Jordan Lee'), 'School', 40);
            await hours(orgApi, jordan, [[30, 'Approved']]);
            // And "Sam Patel" has a "Court Ordered" requirement of 20 hours
            const sam = await requirement(casey, await person(casey.api, 'Sam Patel'), 'Court Ordered', 20);
            // And Jordan is signed in to the portal
            const session = await portalSession(guest, jordan.contactId);
            // When Jordan opens his required hours
            const rows = await ok<RequirementView[]>(await session.post('groups/listMyServiceRequirements'));
            // Then the answer lists one requirement: kind "School", targetHours 40, and hoursDone 30
            expect(rows).toHaveLength(1);
            expect(rows[0]).toMatchObject({
                requirementId: jordan.requirementId,
                kind: 'School',
                targetHours: 40,
                hoursDone: 30
            });
            expect(rows[0].letter ?? null).toBeNull();
            // And Sam's requirement is not in the answer
            expect(rows.map((row) => row.requirementId)).not.toContain(sam.requirementId);
            // And the call stays within 3 SOQL queries and 0 DML statements
            const used = await apexRolledBack<Budget>(
                measured(
                    `PW_GroupsServices.requirements().listMyServiceRequirements(${identityApex(jordan.contactId)});`
                )
            );
            expectWithin(used, { soql: 3, dml: 0, cpu: 500 });
        }
    );

    test(
        'Make the signed verification letter through the document provider once the hours are met @card:GRP-003',
        { tag: '@api' },
        async ({ asPersona, guest, orgApi }) => {
            // Tags: @card:GRP-003 @api @op:Groups.requestVerificationLetter @guest
            const casey = await asPersona('Casey Coordinator');
            // Given "Jordan Lee" has a "School" requirement of 40 hours with 40 Approved hours tied to it
            const jordan = await requirement(casey, await person(casey.api, 'Jordan Lee'), 'School', 40);
            await hours(orgApi, jordan, [[40, 'Approved']]);
            // And a document provider is installed and named in Portwood Settings (the shipped PW_PdfDocumentProvider)
            const session = await portalSession(guest, jordan.contactId);
            // When Jordan asks for the verification letter for that requirement
            const result = await ok<{
                requirement: RequirementView;
                letter: { fileName: string; mimeType: string; contentBase64: string };
            }>(await session.post('groups/requestVerificationLetter', { requirementId: jordan.requirementId }));
            // Then a ContentVersion file with the letter exists, linked to the requirement
            expect(await lettersOn(orgApi, jordan.requirementId)).toBe(1);
            // And the requirement's Letter File ID is that file and its Status is "Met"
            const [record] = await query<{ PW_Letter_File_Id__c: string; PW_Status__c: string }>(
                orgApi,
                `SELECT PW_Letter_File_Id__c, PW_Status__c FROM PW_Service_Requirement__c WHERE Id = '${jordan.requirementId}'`
            );
            expect(record.PW_Status__c).toBe('Met');
            expect(record.PW_Letter_File_Id__c).toBeTruthy();
            // And the answer's requirement has status "Met", letterReady true, and no letter link
            expect(result.requirement).toMatchObject({ status: 'Met', letterReady: true });
            expect(result.requirement.letter ?? null).toBeNull();
            // And the answer's letter has a fileName ending in ".pdf", mimeType "application/pdf", and the PDF as contentBase64
            expect(result.letter.fileName).toMatch(/\.pdf$/);
            expect(result.letter.mimeType).toBe('application/pdf');
            expect(Buffer.from(result.letter.contentBase64, 'base64').subarray(0, 4).toString()).toBe('%PDF');
            // And asking again returns the same file without making a new one
            const again = await ok<{ letter: { contentBase64: string } }>(
                await session.post('groups/requestVerificationLetter', { requirementId: jordan.requirementId })
            );
            expect(again.letter.contentBase64).toBe(result.letter.contentBase64);
            expect(await lettersOn(orgApi, jordan.requirementId)).toBe(1);
            // And the call stays within 5 SOQL queries and 2 DML statements (measured on a second, rolled-back requirement)
            const other = await requirement(casey, await person(casey.api, 'Jordan Lee'), 'School', 1);
            await hours(orgApi, other, [[1, 'Approved']]);
            const used = await apexRolledBack<Budget>(
                measured(
                    `PW_GroupsServices.requirements().requestVerificationLetter(${identityApex(other.contactId)}, '${other.requirementId}');`
                )
            );
            expectWithin(used, { soql: 5, dml: 2 });
        }
    );

    test(
        'Request verification letter is refused: The letter is ready only after the hours are met and approved @card:GRP-003',
        { tag: '@api' },
        async ({ asPersona, guest, orgApi }) => {
            // Tags: @card:GRP-003 @api @op:Groups.requestVerificationLetter @guest @negative
            const casey = await asPersona('Casey Coordinator');
            // Given "Jordan Lee" has a "School" requirement of 40 hours with 30 Approved hours and 10 Pending hours tied to it
            const jordan = await requirement(casey, await person(casey.api, 'Jordan Lee'), 'School', 40);
            await hours(orgApi, jordan, [
                [30, 'Approved'],
                [10, 'Pending']
            ]);
            const session = await portalSession(guest, jordan.contactId);
            // When Jordan asks for the verification letter for that requirement
            const response = await session.post('groups/requestVerificationLetter', {
                requirementId: jordan.requirementId
            });
            // Then the call is refused with "PW_Error_Grp_No_Letter_Yet" and status 400
            await expectRefused(response, 400, 'PW_Error_Grp_No_Letter_Yet');
            // And no ContentVersion is created, and the requirement's Letter File ID stays blank
            expect(await lettersOn(orgApi, jordan.requirementId)).toBe(0);
            const [record] = await query<{ PW_Letter_File_Id__c: string | null }>(
                orgApi,
                `SELECT PW_Letter_File_Id__c FROM PW_Service_Requirement__c WHERE Id = '${jordan.requirementId}'`
            );
            expect(record.PW_Letter_File_Id__c ?? null).toBeNull();
        }
    );

    test(
        'Request verification letter is refused when no document provider is installed @card:GRP-003',
        { tag: '@api' },
        async ({ asPersona, guest, orgApi }) => {
            // Tags: @card:GRP-003 @api @op:Groups.requestVerificationLetter @guest @negative
            const casey = await asPersona('Casey Coordinator');
            const jordan = await requirement(casey, await person(casey.api, 'Jordan Lee'), 'School', 40);
            await hours(orgApi, jordan, [[40, 'Approved']]);
            // And Portwood Settings has a blank Document Provider, so letters are off. Custom metadata cannot be
            // changed from a script, so this runs only where the setting names no installed provider class.
            const installed = await count(orgApi, "SELECT Id FROM ApexClass WHERE Name IN ('PW_PdfDocumentProvider')");
            test.info().annotations.push({ type: 'provider', description: installed ? 'installed' : 'not installed' });
            expect(
                installed,
                'this scenario needs an org whose Document Provider setting names no installed class'
            ).toBe(0);
            const session = await portalSession(guest, jordan.contactId);
            // When Jordan asks for the verification letter for that requirement
            const response = await session.post('groups/requestVerificationLetter', {
                requirementId: jordan.requirementId
            });
            // Then the call is refused with "PW_Error_Rec_No_Document_Provider" and status 400
            await expectRefused(response, 400, 'PW_Error_Rec_No_Document_Provider');
            // And no ContentVersion is created
            expect(await lettersOn(orgApi, jordan.requirementId)).toBe(0);
        }
    );

    test(
        'Request verification letter is refused for a requirement that was removed @card:GRP-003',
        { tag: '@api' },
        async ({ asPersona, guest, orgApi }) => {
            // Tags: @card:GRP-003 @api @op:Groups.requestVerificationLetter @guest @negative
            const casey = await asPersona('Casey Coordinator');
            // Given "Jordan Lee" had a requirement that was deleted
            const jordan = await requirement(casey, await person(casey.api, 'Jordan Lee'), 'School', 40);
            await remove(orgApi, 'PW_Service_Requirement__c', jordan.requirementId);
            const session = await portalSession(guest, jordan.contactId);
            // When Jordan asks for the verification letter for that requirement
            const response = await session.post('groups/requestVerificationLetter', {
                requirementId: jordan.requirementId
            });
            // Then the call is refused with "PW_Error_Not_Found" and status 404
            await expectRefused(response, 404, 'PW_Error_Not_Found');
        }
    );

    test(
        "A volunteer cannot ask for the letter on someone else's requirement @card:GRP-003",
        { tag: '@api' },
        async ({ asPersona, guest, orgApi }) => {
            // Tags: @card:GRP-003 @api @op:Groups.requestVerificationLetter @guest @negative @security
            const casey = await asPersona('Casey Coordinator');
            // Given "Sam Patel" has a "Court Ordered" requirement of 20 hours with 20 Approved hours
            const sam = await requirement(casey, await person(casey.api, 'Sam Patel'), 'Court Ordered', 20);
            await hours(orgApi, sam, [[20, 'Approved']]);
            const before = await query(
                orgApi,
                `SELECT PW_Status__c, PW_Letter_File_Id__c, LastModifiedDate FROM PW_Service_Requirement__c WHERE Id = '${sam.requirementId}'`
            );
            // And "Jordan Lee" is signed in to the portal
            const jordan = await person(casey.api, 'Jordan Lee');
            const session = await portalSession(guest, jordan);
            // When Jordan asks for the verification letter for Sam's requirement
            const response = await session.post('groups/requestVerificationLetter', {
                requirementId: sam.requirementId
            });
            // Then the call is refused with "PW_Error_Not_Found" and status 404, and the person stays signed in
            await expectRefused(response, 404, 'PW_Error_Not_Found');
            await ok(await session.post('groups/listMyServiceRequirements'));
            // And no ContentVersion is created, and Sam's requirement is unchanged
            expect(await lettersOn(orgApi, sam.requirementId)).toBe(0);
            expect(
                await query(
                    orgApi,
                    `SELECT PW_Status__c, PW_Letter_File_Id__c, LastModifiedDate FROM PW_Service_Requirement__c WHERE Id = '${sam.requirementId}'`
                )
            ).toEqual(before);
        }
    );

    test(
        'Groups requirements refuses a missing, expired, or forged session @card:GRP-003',
        { tag: '@api' },
        async ({ asPersona, guest, orgApi }) => {
            // Tags: @card:GRP-003 @api @op:Groups.listMyServiceRequirements @op:Groups.requestVerificationLetter @guest @negative @security
            const casey = await asPersona('Casey Coordinator');
            // Given "Jordan Lee" has a "School" requirement of 40 hours with 40 Approved hours
            const jordan = await requirement(casey, await person(casey.api, 'Jordan Lee'), 'School', 40);
            await hours(orgApi, jordan, [[40, 'Approved']]);
            // And Jordan has a portal session that has expired, one that was revoked, and one without the self scope
            const sessions = await badSessions(guest, orgApi, jordan.contactId);
            // When each of listMyServiceRequirements and requestVerificationLetter is called with each of these sessions
            for (const bad of sessions) {
                for (const [path, body] of [
                    ['groups/listMyServiceRequirements', {}],
                    ['groups/requestVerificationLetter', { requirementId: jordan.requirementId }]
                ] as Array<[string, object]>) {
                    await test.step(`${path} with ${bad.label}`, async () => {
                        // Then every call is refused with "PW_Error_Not_Authorized" and status 401
                        await expectRefused(await bad.post(path, body), 401, 'PW_Error_Not_Authorized');
                    });
                }
            }
            // "No query runs before the refusal" is checked in PW_GuestGroupsResourceTest with Limits.
            // And no ContentVersion is created
            expect(await lettersOn(orgApi, jordan.requirementId)).toBe(0);
        }
    );
});
