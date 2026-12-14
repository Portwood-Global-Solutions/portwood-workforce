// Regression script for GRP-005 (API, through the Apex REST resources): Plan a company team day.
// Skeleton written by tools/generators/regression from the @card:GRP-005 scenarios in
// score/acceptance/grp.feature; filled in by GRP-010. The API half of each scenario: the calls the
// Team days screen makes, as Casey Coordinator. The screen is driven in
// tests/regression/ui/grp/GRP-005.spec.ts. See groups.ts beside this file.

import { expect, test } from '../../lib/fixtures.ts';
import {
    company,
    count,
    create,
    daysFromToday,
    expectRefused,
    ok,
    partner,
    programWithRole,
    query,
    remove,
    staff,
    teamDayRequest,
    thisMonth,
    type PartnerRow,
    type TeamDayView
} from './groups.ts';

test.describe('GRP-005 Plan a company team day', () => {
    test(
        'A coordinator turns a request into a shift for 12 people @card:GRP-005',
        { tag: '@api' },
        async ({ asPersona, orgApi }) => {
            // Tags: @card:GRP-005 @api @ui @op:Groups.listTeamDayRequests @op:Groups.convertTeamDay
            const casey = await asPersona('Casey Coordinator');
            // And a Program "Food Bank" that is Active, and a Team Day Request from "Acme Logistics" for 12 people, New
            const foodBank = await programWithRole(orgApi, 'Food Bank', 'Sorter');
            const requestId = await teamDayRequest(orgApi, company('Acme Logistics'), 'New');
            const listed = await ok<TeamDayView[]>(await staff(casey, 'listTeamDayRequests', { statuses: ['New'] }));
            expect(listed.map((row) => row.requestId)).toContain(requestId);
            const day = daysFromToday(30);
            // When the coordinator picks 9:00 to 12:00 on 30 days from today in "Food Bank" and clicks Make shift
            const answer = await ok<TeamDayView>(
                await staff(casey, 'convertTeamDay', {
                    request: {
                        requestId,
                        eventName: 'Acme Team Day',
                        programId: foodBank.programId,
                        roleId: foodBank.roleId,
                        startsAt: new Date(`${day}T09:00:00`).toISOString(),
                        endsAt: new Date(`${day}T12:00:00`).toISOString(),
                        reservedSpots: 12
                    }
                })
            );
            // Then the request shows Status "Scheduled", and the screen links to the new event
            expect(answer.status).toBe('Scheduled');
            expect(answer.eventId).toBeTruthy();
            // And an Event for Acme exists with Reserved Spots 12, and a Shift for it with People Needed 12
            const [event] = await query<{ PW_Reserved_Spots__c: number }>(
                orgApi,
                `SELECT PW_Reserved_Spots__c FROM PW_Event__c WHERE Id = '${answer.eventId}'`
            );
            expect(event.PW_Reserved_Spots__c).toBe(12);
            expect(
                await count(
                    orgApi,
                    `SELECT Id FROM PW_Shift__c WHERE PW_Event__c = '${answer.eventId}' AND PW_Capacity__c = 12`
                )
            ).toBe(1);
        }
    );

    test('A request for a closed date is flagged @card:GRP-005', { tag: '@api' }, async ({ asPersona, orgApi }) => {
        // Tags: @card:GRP-005 @api @ui @op:Groups.listTeamDayRequests
        const casey = await asPersona('Casey Coordinator');
        // And a Closed Date 30 days from today for all locations, Reason "Holiday"
        const closedOn = daysFromToday(30);
        const closedId = await create(orgApi, 'PW_Closed_Date__c', {
            Name: 'Holiday',
            PW_Date__c: closedOn,
            PW_Reason__c: 'Holiday'
        });
        try {
            // And a Team Day Request from "Acme Logistics" whose dates run from 30 to 37 days from today
            const requestId = await teamDayRequest(orgApi, company('Acme Logistics'), 'New');
            // When the coordinator opens the Team days list
            const rows = await ok<TeamDayView[]>(await staff(casey, 'listTeamDayRequests', { statuses: ['New'] }));
            // Then listTeamDayRequests gives the Acme request closedDays with 30 days from today and reason "Holiday"
            const acme = rows.find((row) => row.requestId === requestId) as TeamDayView;
            expect(acme.closedDays).toContainEqual({ closedOn, reason: 'Holiday' });
        } finally {
            await remove(orgApi, 'PW_Closed_Date__c', closedId);
        }
    });

    test('The partner report shows hours by the team @card:GRP-005', { tag: '@api' }, async ({ asPersona }) => {
        // Tags: @card:GRP-005 @api @ui @op:Groups.getPartnerReport
        const casey = await asPersona('Casey Coordinator');
        // And "Acme Logistics" (Match per Hour 10.00); its three volunteers have 20 Approved hours this month
        const acme = await partner(casey.api, company('Acme Logistics'), 10, [
            [5, 'Approved'],
            [7, 'Approved'],
            [8, 'Approved']
        ]);
        // When the coordinator opens Team days and clicks Partner report for this month
        const rows = await ok<PartnerRow[]>(await staff(casey, 'getPartnerReport', { range: thisMonth() }));
        // Then the report shows "Acme Logistics" with 3 volunteers, 20 hours, and a matching amount of 200.00
        expect(rows.find((row) => row.accountId === acme)).toMatchObject({
            volunteers: 3,
            hours: 20,
            matchingAmount: 200
        });
    });

    test(
        'The team day screen explains a request that is gone @card:GRP-005',
        { tag: '@api' },
        async ({ asPersona, orgApi }) => {
            // Tags: @card:GRP-005 @api @ui @op:Groups.convertTeamDay @negative
            const casey = await asPersona('Casey Coordinator');
            const foodBank = await programWithRole(orgApi, 'Food Bank', 'Sorter');
            // Given the Team days list was loaded, and the Acme request was deleted after the list loaded
            const requestId = await teamDayRequest(orgApi, company('Acme Logistics'), 'New');
            await ok(await staff(casey, 'listTeamDayRequests', { statuses: ['New'] }));
            await remove(orgApi, 'PW_Team_Day_Request__c', requestId);
            const day = daysFromToday(30);
            // When the coordinator clicks Make shift for it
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
            // Then the answer carries "PW_Error_Not_Found" in plain words, and no Event is created
            await expectRefused(response, 404, 'PW_Error_Not_Found');
            expect(
                await count(orgApi, `SELECT Id FROM PW_Event__c WHERE PW_Program__c = '${foodBank.programId}'`)
            ).toBe(0);
        }
    );
});
