// Regression script for SHF-007 (API, through the Apex REST resources): Shift generation service: open shifts.
// Scenarios: the @card:SHF-007 scenarios in score/acceptance/shf.feature. Written apart from the code
// for SHF-008, from the listOpenShifts contract and the scenarios.
//
// Data: the runner's sample data (locations, chapters, people, read through the REST query API),
// and records made through Portwood's own staff operations (saveProgramDraft, publishProgram,
// createShift, publishPattern, cancelShifts, assignPeople). Every program is named with this run's
// stamp, and each list call names this test's programs, so the sample data's own shifts never mix in.

import type { APIResponse } from '@playwright/test';
import { apexRest, expect, test } from '../../lib/fixtures.ts';
import type { OrgApi } from '../../../journeys/lib/org-auth.ts';
import { errorLabel } from '../../lib/labels.ts';

const RUN = Date.now().toString(36);
const DAY_MS = 24 * 60 * 60 * 1000;
const VIEW_FIELDS = [
    'endsAt',
    'eventName',
    'locationName',
    'programName',
    'roleName',
    'shiftId',
    'spotsLeft',
    'startsAt'
];

interface OpenShiftView {
    shiftId: string;
    roleName: string;
    programName: string;
    startsAt: string;
    endsAt: string;
    locationName: string | null;
    eventName: string | null;
    spotsLeft: number | null;
}

interface ProgramView {
    programId: string;
    roles: Array<{ roleId: string; name: string }>;
}

interface RoleSpec {
    roleId?: string;
    name: string;
    visibility: string;
    locationId?: string | null;
}

/** Posts one Portwood operation and returns its JSON answer, failing the test on any error. */
async function call<T>(api: OrgApi, path: string, body: Record<string, unknown>): Promise<T> {
    const response = await api.request.post(apexRest(path), { data: body });
    const text = await response.text();
    expect(response.status(), `${path} answered: ${text.slice(0, 300)}`).toBe(200);
    return JSON.parse(text) as T;
}

/** Runs a SOQL query through the REST query API (a read; nothing is inserted this way). */
async function query<T>(api: OrgApi, soql: string): Promise<T[]> {
    const response = await api.request.get(`/services/data/v${api.apiVersion}/query`, { params: { q: soql } });
    expect(response.status(), `query answered: ${(await response.text()).slice(0, 300)}`).toBe(200);
    return ((await response.json()) as { records: T[] }).records;
}

/** Saves a program with its roles through saveProgramDraft, and publishes it unless asked not to. */
async function program(
    api: OrgApi,
    name: string,
    roles: RoleSpec[],
    options: { chapterId?: string; programId?: string; publish?: boolean } = {}
): Promise<ProgramView> {
    const draft = {
        programId: options.programId ?? null,
        name,
        chapterId: options.chapterId ?? null,
        hoursApprover: 'Org Default',
        roles: roles.map((role) => ({
            roleId: role.roleId ?? null,
            name: role.name,
            locationId: role.locationId ?? null,
            visibility: role.visibility,
            requirementIds: [],
            skillIds: []
        }))
    };
    const saved = await call<ProgramView>(api, 'console/shift-generation/saveProgramDraft', { draft });
    if (options.publish === false) {
        return saved;
    }
    return call<ProgramView>(api, 'console/shift-generation/publishProgram', { programId: saved.programId });
}

/** Makes one three-hour shift by hand through createShift. */
async function shift(
    api: OrgApi,
    roleId: string,
    startsAt: Date,
    visibility: string,
    extra: { capacity?: number; leadContactId?: string } = {}
): Promise<string> {
    const draft = {
        roleId,
        startsAt: startsAt.toISOString(),
        endsAt: new Date(startsAt.getTime() + 3 * 60 * 60 * 1000).toISOString(),
        capacity: extra.capacity ?? 6,
        visibility,
        leadContactId: extra.leadContactId ?? null
    };
    return (await call<{ shiftId: string }>(api, 'console/shift-generation/createShift', { draft })).shiftId;
}

/** Lists open shifts the way the portal does, with no portal session. */
async function openShifts(
    api: OrgApi,
    asked: { programIds?: string[]; chapterIds?: string[]; range?: { startDate: string; endDate: string } }
): Promise<OpenShiftView[]> {
    return call<OpenShiftView[]>(api, 'shift-generation/listOpenShifts', {
        query: { programIds: asked.programIds ?? [], chapterIds: asked.chapterIds ?? [], range: asked.range ?? null }
    });
}

/** A whole day as yyyy-MM-dd, so many days from today (UTC). */
function day(offset: number): string {
    return new Date(Date.now() + offset * DAY_MS).toISOString().slice(0, 10);
}

/** A start time so many days ahead, at a fixed hour (UTC), so shifts made together sort as planned. */
function startsIn(days: number, hour = 15): Date {
    const at = new Date(Date.now() + days * DAY_MS);
    at.setUTCHours(hour, 0, 0, 0);
    return at;
}

/** Checks a Portwood error answer: the status, exactly labelKey and message, and no technical detail. */
async function expectLabeledError(response: APIResponse, status: number, labelKey: string): Promise<void> {
    const text = await response.text();
    expect(response.status(), `status for ${labelKey}; the answer was: ${text.slice(0, 300)}`).toBe(status);
    expect(text).not.toMatch(/<\s*(!doctype|html|body|head)\b/i);
    expect(text).not.toMatch(/\b(System\.\w+Exception|Class\.PW_\w+|line \d+, column \d+|PW_\w+__c)/);
    const body = JSON.parse(text) as Record<string, unknown>;
    expect(Object.keys(body).sort()).toEqual(['labelKey', 'message']);
    expect(body.labelKey).toBe(labelKey);
    expect(body.message).toBe(errorLabel(labelKey));
}

test.describe('SHF-007 Shift generation service: open shifts', () => {
    test("Open shifts for the portal's Sign Up for Shifts page @card:SHF-007", { tag: '@api' }, async ({ orgApi }) => {
        // Given an Active program "Food Rescue" with a Public Role "Sorter" at "Main Warehouse"
        const locations = await call<Array<{ locationId: string; name: string; active: boolean }>>(
            orgApi,
            'console/shift-generation/listLocations',
            {}
        );
        const place =
            locations.find((one) => one.name === 'Main Warehouse' && one.active) ?? locations.find((one) => one.active);
        expect(place, 'the sample data has an active location').toBeDefined();
        const rescue = await program(orgApi, `Food Rescue ${RUN}`, [
            { name: 'Sorter', visibility: 'Public', locationId: place?.locationId }
        ]);
        const sorter = rescue.roles[0].roleId;
        const people = await query<{ Id: string; Name: string }>(
            orgApi,
            'SELECT Id, Name FROM Contact ORDER BY CreatedDate LIMIT 5'
        );
        expect(people.length, 'the sample data has five people').toBe(5);
        const lead = people[4];
        // And "Sorter" has these shifts (Past Sort is checked by every answer starting in the future)
        const sat = await shift(orgApi, sorter, startsIn(3), 'Same as Role', { leadContactId: lead.Id });
        const sun = await shift(orgApi, sorter, startsIn(4), 'Public');
        const full = await shift(orgApi, sorter, startsIn(3, 19), 'Public', { capacity: 2 });
        const gone = await shift(orgApi, sorter, startsIn(5), 'Public');
        await shift(orgApi, sorter, startsIn(6), 'Volunteers Only');
        await shift(orgApi, sorter, startsIn(7), 'Invite Only');
        await call(orgApi, 'console/shift-generation/cancelShifts', {
            request: { shiftIds: [gone], reason: 'Regression check', offerAlternatives: false }
        });
        for (const [shiftId, contacts] of [
            [sat, people.slice(0, 2)],
            [full, people.slice(2, 4)]
        ] as const) {
            await call(orgApi, 'console/assignment/assignPeople', {
                request: { shiftId, contactIds: contacts.map((person) => person.Id), groupId: null, notify: 'None' }
            });
        }
        // And "Sorter" has an Open-Ended (drop-in) Public shift "Drop Sort": no staff operation makes an
        // Open-Ended shift (ShiftDraft has no such field), so the drop-in case, spotsLeft null, is checked
        // by the Apex test aDropInShiftWithNoLimitOnPeopleIsListed, and this script checks the other rows
        // And a Draft program "Garden Days" with a Public Role "Weeder" and an Open shift next Saturday
        const garden = await program(orgApi, `Garden Days ${RUN}`, [{ name: 'Weeder', visibility: 'Public' }], {
            publish: false
        });
        await orgApi.request.post(apexRest('console/shift-generation/createShift'), {
            data: {
                draft: {
                    roleId: garden.roles[0].roleId,
                    startsAt: startsIn(3).toISOString(),
                    endsAt: startsIn(3, 18).toISOString(),
                    capacity: 6,
                    visibility: 'Public',
                    leadContactId: null
                }
            }
        });

        // When a person with no session lists open shifts
        const response = await orgApi.request.post(apexRest('shift-generation/listOpenShifts'), {
            data: { query: { programIds: [rescue.programId, garden.programId], chapterIds: [] } }
        });
        const text = await response.text();
        expect(response.status(), text.slice(0, 300)).toBe(200);
        const views = JSON.parse(text) as OpenShiftView[];

        // Then the answer has "Sat Sort" then "Sun Sort", soonest first (and "Drop Sort" in the Apex test)
        expect(views.map((view) => view.shiftId)).toEqual([sat, sun]);
        // And "Sat Sort" has roleName "Sorter", programName "Food Rescue", locationName "Main Warehouse", and spotsLeft 4
        expect(views[0]).toMatchObject({
            roleName: 'Sorter',
            programName: `Food Rescue ${RUN}`,
            locationName: place?.name,
            spotsLeft: 4
        });
        for (const view of views) {
            expect(Object.keys(view).sort()).toEqual(VIEW_FIELDS);
            expect(new Date(view.startsAt).getTime()).toBeGreaterThan(Date.now());
        }
        // And no answer names a person booked on a shift or a shift lead
        for (const person of people) {
            expect(text).not.toContain(person.Id.slice(0, 15));
            expect(text).not.toContain(person.Name);
        }
    });

    test(
        'A shift set to Same as Role follows its role, and its role follows the program @card:SHF-007',
        { tag: '@api' },
        async ({ orgApi }) => {
            // Given an Active program with a Role in it set to "Same as Program"
            // (No staff operation sets a program's Who Can See It, so the program keeps its default,
            // Public, and this script moves the role instead: the shift must follow the role, and the
            // role must follow the program. The Apex tests change the program itself.)
            const rescue = await program(orgApi, `Food Rescue Chain ${RUN}`, [
                { name: 'Sorter', visibility: 'Same as Program' }
            ]);
            const sorter = rescue.roles[0].roleId;
            // And an Open shift next Saturday for "Sorter" with Who Can See It "Same as Role"
            const sat = await shift(orgApi, sorter, startsIn(4), 'Same as Role');

            // When a person with no session lists open shifts
            const followsProgram = await openShifts(orgApi, { programIds: [rescue.programId] });
            // Then the shift shows, because its role follows the Public program
            expect(followsProgram.map((view) => view.shiftId)).toEqual([sat]);

            // And after the role is set to "Volunteers Only", the same call lists nothing
            await program(
                orgApi,
                `Food Rescue Chain ${RUN}`,
                [{ roleId: sorter, name: 'Sorter', visibility: 'Volunteers Only' }],
                {
                    programId: rescue.programId,
                    publish: false
                }
            );
            expect(await openShifts(orgApi, { programIds: [rescue.programId] })).toEqual([]);

            // And after the role follows the program again, the same call lists the shift
            await program(
                orgApi,
                `Food Rescue Chain ${RUN}`,
                [{ roleId: sorter, name: 'Sorter', visibility: 'Same as Program' }],
                {
                    programId: rescue.programId,
                    publish: false
                }
            );
            const again = await openShifts(orgApi, { programIds: [rescue.programId] });
            expect(again.map((view) => view.shiftId)).toEqual([sat]);
        }
    );

    test('Open shifts filtered by program, chapter, and dates @card:SHF-007', { tag: '@api' }, async ({ orgApi }) => {
        // Given Active programs "North Pantry" in chapter "North" and "South Pantry" in chapter "South",
        // each with a Public Role and an Open shift next Saturday and in five weeks
        const chapters = await query<{ Id: string; Name: string }>(
            orgApi,
            'SELECT Id, Name FROM PW_Chapter__c ORDER BY Name LIMIT 2'
        );
        expect(chapters.length, 'the sample data has two chapters').toBe(2);
        const [north, south] = chapters;
        const northPantry = await program(orgApi, `North Pantry ${RUN}`, [{ name: 'Packer', visibility: 'Public' }], {
            chapterId: north.Id
        });
        const southPantry = await program(orgApi, `South Pantry ${RUN}`, [{ name: 'Packer', visibility: 'Public' }], {
            chapterId: south.Id
        });
        const northSoon = await shift(orgApi, northPantry.roles[0].roleId, startsIn(5), 'Public');
        await shift(orgApi, northPantry.roles[0].roleId, startsIn(35), 'Public');
        const southSoon = await shift(orgApi, southPantry.roles[0].roleId, startsIn(5), 'Public');
        const southLater = await shift(orgApi, southPantry.roles[0].roleId, startsIn(35), 'Public');
        await shift(orgApi, southPantry.roles[0].roleId, startsIn(90), 'Public');
        const both = [northPantry.programId, southPantry.programId];

        // When a person with no session lists open shifts for program "North Pantry" from today to two weeks ahead
        const northTwoWeeks = await openShifts(orgApi, {
            programIds: [northPantry.programId],
            range: { startDate: day(0), endDate: day(14) }
        });
        // Then the answer has 1 OpenShiftView, the "North Pantry" shift next Saturday
        expect(northTwoWeeks.map((view) => view.shiftId)).toEqual([northSoon]);

        // And listing for chapter "South" with no dates gives both "South Pantry" shifts, the next 60 days by default
        // (the program filter names both programs, so the sample data's own South shifts stay out)
        const southDefault = await openShifts(orgApi, { programIds: both, chapterIds: [south.Id] });
        expect(southDefault.map((view) => view.shiftId)).toEqual([southSoon, southLater]);
    });

    test(
        'List open shifts is refused for a range that ends before it starts @card:SHF-007',
        { tag: '@api' },
        async ({ orgApi }) => {
            // When a person with no session lists open shifts from next Monday to last Monday
            const response = await orgApi.request.post(apexRest('shift-generation/listOpenShifts'), {
                data: { query: { programIds: [], chapterIds: [], range: { startDate: day(7), endDate: day(-7) } } }
            });
            // Then the call is refused with "PW_Error_Validation"
            // And the answer gives the labelKey and plain words, and no stack trace or field names
            await expectLabeledError(response, 400, 'PW_Error_Validation');
        }
    );

    test(
        'Open shifts with 250 public shifts ahead stays within budget @card:SHF-007',
        { tag: '@api' },
        async ({ orgApi }) => {
            // Given an Active program "Food Rescue" with a Public Role and 250 Open shifts over the next 60 days
            // (five daily schedules over the next eight weeks, made through publishPattern)
            const rescue = await program(orgApi, `Food Rescue Bulk ${RUN}`, [{ name: 'Sorter', visibility: 'Public' }]);
            const sorter = rescue.roles[0].roleId;
            let made = 0;
            for (const startTime of ['07:00', '09:00', '11:00', '13:00', '15:00']) {
                const result = await call<{ created: number }>(orgApi, 'console/shift-generation/publishPattern', {
                    draft: {
                        roleId: sorter,
                        rule: 'FREQ=DAILY',
                        startTime,
                        durationMinutes: 90,
                        capacity: 4,
                        startsOn: day(1),
                        weeksAhead: 8,
                        skipDates: [],
                        visibility: 'Same as Role'
                    }
                });
                made += result.created;
            }
            expect(made, 'at least 250 shifts were made').toBeGreaterThanOrEqual(250);

            // When a person with no session lists open shifts
            const started = Date.now();
            const views = await openShifts(orgApi, { programIds: [rescue.programId] });
            const took = Date.now() - started;

            // Then the answer has the first 200 OpenShiftViews, soonest first
            expect(views).toHaveLength(200);
            const starts = views.map((view) => new Date(view.startsAt).getTime());
            expect(starts).toEqual([...starts].sort((a, b) => a - b));
            expect(starts[0]).toBeGreaterThan(Date.now() - took);
            // And the call uses at most 2 SOQL queries and 1500 ms of CPU
            // (the limits are measured inside the org by the Apex test; from outside, the whole round
            // trip, network included, stays well under the 10-second synchronous limit)
            expect(took).toBeLessThan(10_000);
        }
    );
});
