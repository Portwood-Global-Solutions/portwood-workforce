// Regression script for GRP-002 (API, through the Apex REST resources): Groups service: team days.
// Skeleton written by tools/generators/regression from the @card:GRP-002 scenarios in
// score/acceptance/grp.feature; filled in by GRP-010, a test writer other than GRP-002's builder.
// How the Givens are met: see groups.ts beside this file. Company names carry the run's mark so a
// rerun never meets an earlier run's requests or Accounts.
//
// Email: the scratch org sends at most 15 a day. Only the first scenario posts the real public form
// (one PW_Team_Day_Received email to an example.com address). The rate limit runs its four requests
// in rolled-back Apex, where nothing is sent.

import { expect, test } from '../../lib/fixtures.ts';
import {
    apexRolledBack,
    company,
    count,
    daysFromToday,
    expectRefused,
    expectStaffRefused,
    expectWithin,
    measured,
    ok,
    partner,
    programWithRole,
    query,
    remove,
    RUN,
    staff,
    teamDayRequest,
    thisMonth,
    thisYear,
    type Budget,
    type PartnerRow,
    type TeamDayView
} from './groups.ts';

test.describe('GRP-002 Groups service: team days', () => {
    test(
        'A company asks for a team day from the public form @card:GRP-002',
        { tag: '@api' },
        async ({ guest, orgApi }) => {
            // Tags: @card:GRP-002 @api @op:Groups.requestTeamDay @public
            // Given no session, and no Team Day Request exists for "Acme Logistics"
            const acme = company('Acme Logistics');
            const patEmail = `pat.morgan.${RUN}@example.com`;
            // When someone sends the team day form for "Acme Logistics" from "Pat Morgan", for 12 people
            const response = await guest.post('groups/requestTeamDay', {
                request: {
                    companyName: acme,
                    contactName: 'Pat Morgan',
                    contactEmail: patEmail,
                    headcount: 12,
                    earliestDate: daysFromToday(30),
                    latestDate: daysFromToday(37),
                    interests: 'Outdoor work is fine'
                }
            });
            // And the answer is accepted true with a thank-you messageKey, and holds no other fields
            const answer = await ok<{ accepted: boolean; messageKey: string }>(response);
            expect(Object.keys(answer).sort()).toEqual(['accepted', 'messageKey']);
            expect(answer.accepted).toBe(true);
            expect(answer.messageKey).toBeTruthy();
            // Then a Team Day Request exists with the company, requester, headcount, interests, and Status "New"
            const rows = await query<Record<string, unknown>>(
                orgApi,
                'SELECT PW_Company_Name__c, PW_Requester_Name__c, PW_Requester_Email__c, PW_Headcount__c, PW_Interests__c, ' +
                    `PW_Status__c, PW_Earliest_Date__c, PW_Latest_Date__c FROM PW_Team_Day_Request__c WHERE PW_Company_Name__c = '${acme}'`
            );
            expect(rows).toHaveLength(1);
            expect(rows[0]).toMatchObject({
                PW_Requester_Name__c: 'Pat Morgan',
                PW_Requester_Email__c: patEmail,
                PW_Headcount__c: 12,
                PW_Interests__c: 'Outdoor work is fine',
                PW_Status__c: 'New',
                // And its Earliest Date is 30 days from today and its Latest Date is 37 days from today
                PW_Earliest_Date__c: daysFromToday(30),
                PW_Latest_Date__c: daysFromToday(37)
            });
            // And no Contact is created
            expect(await count(orgApi, `SELECT Id FROM Contact WHERE Email = '${patEmail}'`)).toBe(0);
            // And a PW_Team_Day_Received email is queued to the requester (sent from a Queueable, so wait for it)
            let received = 0;
            for (let attempt = 0; attempt < 20 && received === 0; attempt += 1) {
                received = await count(
                    orgApi,
                    `SELECT Id FROM PW_Message__c WHERE PW_Email_Address__c = '${patEmail}' AND PW_Template_Name__c = 'PW_Team_Day_Received'`
                );
                if (received === 0) await new Promise((done) => setTimeout(done, 3000));
            }
            expect(received, 'the PW_Team_Day_Received message').toBe(1);
            // And a PW_Team_Day_New email is queued to the Help Email in Portwood Settings (when one is set):
            // the shipped settings have no Help Email, so PW_GroupsTeamDaysSystemTest covers that send.
            // And the rate limit bucket for that email and IP counts one more request: shown by the next scenario.
        }
    );

    test(
        'Request team day is refused when the email is not an email address @card:GRP-002',
        { tag: '@api' },
        async ({ guest, orgApi }) => {
            // Tags: @card:GRP-002 @api @op:Groups.requestTeamDay @public @negative
            const acme = company('Acme Bad Email');
            // When someone sends the team day form for "Acme Logistics" with contactEmail "pat at acme" and headcount 12
            const response = await guest.post('groups/requestTeamDay', {
                request: {
                    companyName: acme,
                    contactName: 'Pat Morgan',
                    contactEmail: 'pat at acme',
                    headcount: 12,
                    earliestDate: daysFromToday(30),
                    latestDate: daysFromToday(37)
                }
            });
            // Then the call is refused with "PW_Error_Validation" and status 400
            await expectRefused(response, 400, 'PW_Error_Validation');
            // And no Team Day Request is created
            expect(
                await count(orgApi, `SELECT Id FROM PW_Team_Day_Request__c WHERE PW_Company_Name__c = '${acme}'`)
            ).toBe(0);
        }
    );

    test('Request team day is refused past the limit for one email and IP @card:GRP-002', { tag: '@api' }, async () => {
        // Tags: @card:GRP-002 @api @op:Groups.requestTeamDay @public @negative @security
        // Run as the admin and rolled back, so the four requests send no email. Portwood Settings has
        // Team Day Requests per Day 3, the default.
        const acme = company('Acme Limit');
        const result = await apexRolledBack<{ answers: string[]; saved: number }>(
            [
                'List<String> answers = new List<String>();',
                'for (Integer i = 0; i < 4; i++) {',
                '    PW_TeamDayRequestInputDto r = new PW_TeamDayRequestInputDto();',
                `    r.companyName = '${acme}'; r.contactName = 'Pat Morgan'; r.contactEmail = 'pat.limit.${RUN}@example.com';`,
                '    r.headcount = 12; r.earliestDate = Date.today().addDays(30); r.latestDate = Date.today().addDays(37);',
                "    try { PW_GroupsServices.teamDays().requestTeamDay(r); answers.add('accepted'); }",
                '    catch (PW_Exception e) { answers.add(e.getLabelKey()); }',
                '}',
                "out.put('answers', answers);",
                `out.put('saved', [SELECT COUNT() FROM PW_Team_Day_Request__c WHERE PW_Company_Name__c = '${acme}']);`
            ].join('\n')
        );
        // Given 3 team day requests were already sent today from that email
        expect(result.answers.slice(0, 3)).toEqual(['accepted', 'accepted', 'accepted']);
        // When someone sends the team day form again, then the call is refused with "PW_Error_Rate_Limited"
        // (status 429: PW_RestSupport maps PW_Error_Rate_Limited to 429, checked in PW_RestSupportTest)
        expect(result.answers[3]).toBe('PW_Error_Rate_Limited');
        // And no Team Day Request is created by the refused call
        expect(result.saved).toBe(3);
    });

    test('Team day requests for staff @card:GRP-002', { tag: '@api' }, async ({ asPersona, orgApi }) => {
        // Tags: @card:GRP-002 @api @op:Groups.listTeamDayRequests
        const casey = await asPersona('Casey Coordinator');
        // And three Team Day Requests: "Acme Logistics" New, "Harbor Credit Union" Scheduled, "Lincoln Bank" Declined
        const acme = await teamDayRequest(orgApi, company('Acme Logistics'), 'New', {
            PW_Interests__c: 'Outdoor work is fine'
        });
        const harbor = await teamDayRequest(orgApi, company('Harbor Credit Union'), 'Scheduled');
        const lincoln = await teamDayRequest(orgApi, company('Lincoln Bank'), 'Declined');
        // When the coordinator lists team day requests with statuses "New" and "Scheduled"
        const rows = await ok<TeamDayView[]>(
            await staff(casey, 'listTeamDayRequests', { statuses: ['New', 'Scheduled'] })
        );
        const byId = new Map(rows.map((row) => [row.requestId, row]));
        // Then the answer lists "Acme Logistics" with status "New" and "Harbor Credit Union" with status "Scheduled"
        expect(byId.get(acme)).toMatchObject({ companyName: company('Acme Logistics'), status: 'New' });
        expect(byId.get(harbor)).toMatchObject({ companyName: company('Harbor Credit Union'), status: 'Scheduled' });
        // And "Lincoln Bank" is not in the answer
        expect(byId.has(lincoln)).toBe(false);
        // And each row has companyName, contactName, contactEmail, headcount, earliestDate, latestDate, interests, status, and closedDays
        const row = byId.get(acme) as TeamDayView;
        for (const key of [
            'companyName',
            'contactName',
            'contactEmail',
            'headcount',
            'earliestDate',
            'latestDate',
            'interests',
            'status',
            'closedDays'
        ]) {
            expect(row, key).toHaveProperty(key);
        }
        expect(Array.isArray(row.closedDays)).toBe(true);
    });

    test(
        'A user with no Portwood permission set sees no team day requests @card:GRP-002',
        { tag: '@api' },
        async ({ asPersona, orgApi }) => {
            // Tags: @card:GRP-002 @api @op:Groups.listTeamDayRequests @negative @security
            const una = await asPersona('Una Unlisted');
            const acme = await teamDayRequest(orgApi, company('Acme Hidden'), 'New');
            const before = await query(
                orgApi,
                `SELECT PW_Status__c, LastModifiedDate FROM PW_Team_Day_Request__c WHERE Id = '${acme}'`
            );
            // When that user lists team day requests with status "New"
            const response = await staff(una, 'listTeamDayRequests', { statuses: ['New'] });
            // Then the call is refused with "PW_Error_Not_Authorized" before the service runs
            await expectStaffRefused(response);
            // And the Team Day Request is unchanged
            expect(
                await query(
                    orgApi,
                    `SELECT PW_Status__c, LastModifiedDate FROM PW_Team_Day_Request__c WHERE Id = '${acme}'`
                )
            ).toEqual(before);
        }
    );

    test('List 200 team day requests in one call @card:GRP-002', { tag: '@api' }, async () => {
        // Tags: @card:GRP-002 @api @op:Groups.listTeamDayRequests @bulk
        // Run as the admin and rolled back: 200 New requests made for the call, then the call measured.
        const result = await apexRolledBack<Budget & { listed: number; ours: number }>(
            [
                'List<PW_Team_Day_Request__c> rows = new List<PW_Team_Day_Request__c>();',
                `for (Integer i = 0; i < 200; i++) { rows.add(new PW_Team_Day_Request__c(PW_Company_Name__c = 'Bulk ${RUN} ' + i, PW_Headcount__c = 10, PW_Status__c = 'New', PW_Earliest_Date__c = Date.today().addDays(30), PW_Latest_Date__c = Date.today().addDays(37))); }`,
                'insert rows;',
                'List<PW_TeamDayViewDto> answer;',
                measured("answer = PW_GroupsServices.teamDays().listTeamDayRequests(new List<String>{ 'New' });"),
                "Integer ours = 0; for (PW_TeamDayViewDto v : answer) { if (v.companyName.startsWith('Bulk " +
                    RUN +
                    "')) ours++; }",
                "out.put('listed', answer.size()); out.put('ours', ours);"
            ].join('\n')
        );
        // Then the answer lists 200 requests (the 200 made here, among any New ones already in the org)
        expect(result.ours).toBe(200);
        // And the call stays within 2 SOQL queries, 0 DML statements, and 500 ms of CPU
        expectWithin(result, { soql: 2, dml: 0, cpu: 500 });
    });

    test(
        'Turn a team day request into an event with a reserved block of spots @card:GRP-002',
        { tag: '@api' },
        async ({ asPersona, orgApi }) => {
            // Tags: @card:GRP-002 @api @op:Groups.convertTeamDay
            const casey = await asPersona('Casey Coordinator');
            // And a Program "Food Bank" that is Active, with a Role "Sorter"
            const foodBank = await programWithRole(orgApi, 'Food Bank', 'Sorter');
            // And a Team Day Request from "Acme Logistics" for 12 people with Status "New"
            const acmeName = company('Acme Logistics');
            const requestId = await teamDayRequest(orgApi, acmeName, 'New');
            const day = daysFromToday(30);
            const startsAt = new Date(`${day}T09:00:00`).toISOString();
            const endsAt = new Date(`${day}T12:00:00`).toISOString();
            // When the coordinator turns the request into an event "Acme Team Day" for the role "Sorter", 9:00 to 12:00, 12 spots
            const answer = await ok<TeamDayView>(
                await staff(casey, 'convertTeamDay', {
                    request: {
                        requestId,
                        eventName: 'Acme Team Day',
                        programId: foodBank.programId,
                        roleId: foodBank.roleId,
                        startsAt,
                        endsAt,
                        reservedSpots: 12
                    }
                })
            );
            // Then an Event "Acme Team Day" exists in "Food Bank" with that Start and End, Reserved Spots 12, and the request
            const [event] = await query<Record<string, unknown> & { Id: string }>(
                orgApi,
                `SELECT Id, Name, PW_Program__c, PW_Start__c, PW_End__c, PW_Reserved_Spots__c, PW_Team_Day_Request__c FROM PW_Event__c WHERE PW_Team_Day_Request__c = '${requestId}'`
            );
            expect(event).toMatchObject({
                Name: 'Acme Team Day',
                PW_Program__c: foodBank.programId,
                PW_Reserved_Spots__c: 12,
                PW_Team_Day_Request__c: requestId
            });
            expect(new Date(event.PW_Start__c as string).getTime()).toBe(new Date(startsAt).getTime());
            expect(new Date(event.PW_End__c as string).getTime()).toBe(new Date(endsAt).getTime());
            // And the request has Status "Scheduled", Event "Acme Team Day", and Company set to an Account with Corporate Partner checked
            const [request] = await query<{
                PW_Status__c: string;
                PW_Event__c: string;
                PW_Account__c: string;
                PW_Account__r: { Name: string; PW_Is_Corporate_Partner__c: boolean };
            }>(
                orgApi,
                `SELECT PW_Status__c, PW_Event__c, PW_Account__c, PW_Account__r.Name, PW_Account__r.PW_Is_Corporate_Partner__c FROM PW_Team_Day_Request__c WHERE Id = '${requestId}'`
            );
            expect(request).toMatchObject({ PW_Status__c: 'Scheduled', PW_Event__c: event.Id });
            expect(request.PW_Account__r).toMatchObject({ Name: acmeName, PW_Is_Corporate_Partner__c: true });
            // And a Volunteer Group "Acme Logistics" of Group Type "Company Team" exists with Account "Acme Logistics"
            expect(
                await count(
                    orgApi,
                    `SELECT Id FROM PW_Volunteer_Group__c WHERE Name = '${acmeName}' AND PW_Group_Type__c = 'Company Team' AND PW_Account__c = '${request.PW_Account__c}'`
                )
            ).toBe(1);
            // And a Shift for the event exists with People Needed 12, made through ShiftGeneration.createShift
            const shifts = await query<{ PW_Capacity__c: number; PW_Role__c: string }>(
                orgApi,
                `SELECT PW_Capacity__c, PW_Role__c FROM PW_Shift__c WHERE PW_Event__c = '${event.Id}'`
            );
            expect(shifts).toEqual([expect.objectContaining({ PW_Capacity__c: 12, PW_Role__c: foodBank.roleId })]);
            // And the answer has status "Scheduled" and eventId set to the new Event
            expect(answer).toMatchObject({ requestId, status: 'Scheduled', eventId: event.Id });
        }
    );

    test(
        'Convert team day is refused for a request that was removed @card:GRP-002',
        { tag: '@api' },
        async ({ asPersona, orgApi }) => {
            // Tags: @card:GRP-002 @api @op:Groups.convertTeamDay @negative
            const casey = await asPersona('Casey Coordinator');
            const foodBank = await programWithRole(orgApi, 'Food Bank', 'Sorter');
            // And a Team Day Request from "Acme Logistics" that was deleted
            const requestId = await teamDayRequest(orgApi, company('Acme Gone'), 'New');
            await remove(orgApi, 'PW_Team_Day_Request__c', requestId);
            const day = daysFromToday(30);
            // When the coordinator turns that request into an event "Acme Team Day"
            const response = await staff(casey, 'convertTeamDay', {
                request: {
                    requestId,
                    eventName: 'Acme Team Day',
                    programId: foodBank.programId,
                    roleId: foodBank.roleId,
                    startsAt: new Date(`${day}T09:00:00`).toISOString(),
                    endsAt: new Date(`${day}T12:00:00`).toISOString(),
                    reservedSpots: 12
                }
            });
            // Then the call is refused with "PW_Error_Not_Found"
            await expectRefused(response, 404, 'PW_Error_Not_Found');
            // And no Event is created
            expect(
                await count(orgApi, `SELECT Id FROM PW_Event__c WHERE PW_Program__c = '${foodBank.programId}'`)
            ).toBe(0);
        }
    );

    test(
        'Convert team day is refused when the event ends before it starts @card:GRP-002',
        { tag: '@api' },
        async ({ asPersona, orgApi }) => {
            // Tags: @card:GRP-002 @api @op:Groups.convertTeamDay @negative
            const casey = await asPersona('Casey Coordinator');
            const foodBank = await programWithRole(orgApi, 'Food Bank', 'Sorter');
            const requestId = await teamDayRequest(orgApi, company('Acme Backwards'), 'New');
            const day = daysFromToday(30);
            // When the coordinator turns it into an event that starts at 12:00 and ends at 9:00 on the same day
            const response = await staff(casey, 'convertTeamDay', {
                request: {
                    requestId,
                    eventName: 'Acme Team Day',
                    programId: foodBank.programId,
                    roleId: foodBank.roleId,
                    startsAt: new Date(`${day}T12:00:00`).toISOString(),
                    endsAt: new Date(`${day}T09:00:00`).toISOString(),
                    reservedSpots: 12
                }
            });
            // Then the call is refused with "PW_Error_Shf_Ends_Before_Start"
            await expectRefused(response, 400, 'PW_Error_Shf_Ends_Before_Start');
            // And the request still has Status "New"
            const [request] = await query<{ PW_Status__c: string }>(
                orgApi,
                `SELECT PW_Status__c FROM PW_Team_Day_Request__c WHERE Id = '${requestId}'`
            );
            expect(request.PW_Status__c).toBe('New');
            // And no Event is created
            expect(
                await count(orgApi, `SELECT Id FROM PW_Event__c WHERE PW_Program__c = '${foodBank.programId}'`)
            ).toBe(0);
        }
    );

    test(
        'Convert team day is refused when the role is not in the program @card:GRP-002',
        { tag: '@api' },
        async ({ asPersona, orgApi }) => {
            // Tags: @card:GRP-002 @api @op:Groups.convertTeamDay @negative
            const casey = await asPersona('Casey Coordinator');
            // And Programs "Food Bank" and "Youth Mentoring", and a Role "Tutor" in "Youth Mentoring"
            const foodBank = await programWithRole(orgApi, 'Food Bank', 'Sorter');
            const mentoring = await programWithRole(orgApi, 'Youth Mentoring', 'Tutor');
            const requestId = await teamDayRequest(orgApi, company('Acme Wrong Role'), 'New');
            const day = daysFromToday(30);
            // When the coordinator turns it into an event in "Food Bank" for the role "Tutor"
            const response = await staff(casey, 'convertTeamDay', {
                request: {
                    requestId,
                    eventName: 'Acme Team Day',
                    programId: foodBank.programId,
                    roleId: mentoring.roleId,
                    startsAt: new Date(`${day}T09:00:00`).toISOString(),
                    endsAt: new Date(`${day}T12:00:00`).toISOString(),
                    reservedSpots: 12
                }
            });
            // Then the call is refused with "PW_Error_Validation"
            await expectRefused(response, 400, 'PW_Error_Validation');
            // And no Event or Shift is created
            expect(
                await count(orgApi, `SELECT Id FROM PW_Event__c WHERE PW_Program__c = '${foodBank.programId}'`)
            ).toBe(0);
            expect(await count(orgApi, `SELECT Id FROM PW_Shift__c WHERE PW_Role__c = '${mentoring.roleId}'`)).toBe(0);
        }
    );

    test('Hours by company and the matching amount each owes @card:GRP-002', { tag: '@api' }, async ({ asPersona }) => {
        // Tags: @card:GRP-002 @api @op:Groups.getPartnerReport
        // The partner Accounts, volunteers, and hours are saved by Casey, so Casey can see them (user mode).
        const casey = await asPersona('Casey Coordinator');
        // And "Acme Logistics" (Match per Hour 10.00): three volunteers with Approved hours 4, 6, and 10 this month,
        // and one more Time Entry this month of 5 hours with Status "Pending"
        const acme = await partner(casey.api, company('Acme Logistics'), 10, [
            [4, 'Approved'],
            [6, 'Approved'],
            [10, 'Approved'],
            [5, 'Pending']
        ]);
        // And "Harbor Credit Union" (Match per Hour 5.00) with one volunteer with 8 Approved hours this month
        const harbor = await partner(casey.api, company('Harbor Credit Union'), 5, [[8, 'Approved']]);
        // When the coordinator runs the partner report for this month
        const rows = await ok<PartnerRow[]>(await staff(casey, 'getPartnerReport', { range: thisMonth() }));
        const byAccount = new Map(rows.map((row) => [row.accountId, row]));
        // Then the "Acme Logistics" row has volunteers 3, hours 20, matchingRate 10.00, and matchingAmount 200.00
        expect(byAccount.get(acme)).toMatchObject({ volunteers: 3, hours: 20, matchingRate: 10, matchingAmount: 200 });
        // And the "Harbor Credit Union" row has volunteers 1, hours 8, matchingRate 5.00, and matchingAmount 40.00
        expect(byAccount.get(harbor)).toMatchObject({ volunteers: 1, hours: 8, matchingRate: 5, matchingAmount: 40 });
        // And the pending 5 hours are not counted (Acme's hours are 20, not 25)
    });

    test(
        'The matching amount stops at the yearly match limit @card:GRP-002',
        { tag: '@api' },
        async ({ asPersona }) => {
            // Tags: @card:GRP-002 @api @op:Groups.getPartnerReport
            // The partner Accounts, volunteers, and hours are saved by Casey, so Casey can see them (user mode).
            const casey = await asPersona('Casey Coordinator');
            // And "Acme Logistics" with Match per Hour 10.00 and Yearly Match Limit 150.00; its volunteers have 20 Approved hours
            const acme = await partner(casey.api, company('Acme Capped'), 10, [[20, 'Approved']], 150);
            // When the coordinator runs the partner report for this year
            const rows = await ok<PartnerRow[]>(await staff(casey, 'getPartnerReport', { range: thisYear() }));
            // Then the "Acme Logistics" row has hours 20 and matchingAmount 150.00
            expect(rows.find((row) => row.accountId === acme)).toMatchObject({ hours: 20, matchingAmount: 150 });
        }
    );
});
