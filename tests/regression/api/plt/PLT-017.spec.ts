// Regression script for PLT-017 (API, through the Apex REST resources): Stand in for contract operations not built yet, so a fresh build compiles.
// Skeleton written by tools/generators/regression from the @card:PLT-017 scenarios in
// score/acceptance/plt.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).
//
// npm run contracts:gaps runs in the checks, not against an org. Against the org this script proves
// what a deploy of force-app/core leaves behind: the live classes that hold the stand-ins are there
// and compiled, and Hours.getHoursTotals answers with a range, its range fields blank until HRS-014.
// Hours.sumHours has system callers only and no REST route, so its PW_Error_Not_Implemented answer is
// proved in PW_ContractStandInsTest.

import { apexRest, expect, test } from '../../lib/fixtures.ts';
import type { OrgApi } from '../../../journeys/lib/org-auth.ts';

const LIVE_CLASSES = [
    'PW_ImportSheetsStandIns',
    'PW_HoursEntryService',
    'PW_PeopleDirectoryService',
    'PW_ImportSheetsService'
];

interface Totals {
    contactId: string;
    lifetimeHours: number;
    rangeHours?: number | null;
    rangeValueOfTime?: number | null;
    rangeShifts?: number | null;
}

async function query<T>(api: OrgApi, soql: string, tooling = false): Promise<T[]> {
    const path = tooling ? 'tooling/query' : 'query';
    const response = await api.request.get(`/services/data/v${api.apiVersion}/${path}`, { params: { q: soql } });
    const text = await response.text();
    expect(response.status(), `query answered: ${text.slice(0, 300)}`).toBe(200);
    return (JSON.parse(text) as { records: T[] }).records;
}

async function totals(api: OrgApi, body: object): Promise<Totals[]> {
    const response = await api.request.post(apexRest('console/hours/getHoursTotals'), { data: body });
    const text = await response.text();
    expect(response.status(), `getHoursTotals answered: ${text.slice(0, 300)}`).toBe(200);
    return JSON.parse(text) as Totals[];
}

test.describe('PLT-017 Stand in for contract operations not built yet, so a fresh build compiles', () => {
    test(
        'A fresh build compiles while some operations are not built yet @card:PLT-017',
        { tag: '@api' },
        async ({ orgApi: api }) => {
            // Tags: @card:PLT-017 @api
            // Given m1/integration with SET-011, SET-012, TRN-007, and ASG-014 merged
            // When the maintainer runs npm run contracts:gaps and deploys force-app/core to a fresh scratch org
            // Then no live service lacks an operation its contract declares, and the deploy compiles
            const names = LIVE_CLASSES.map((name) => `'${name}'`).join(',');
            const classes = await query<{ Name: string; IsValid: boolean; Status: string }>(
                api,
                `SELECT Name, IsValid, Status FROM ApexClass WHERE Name IN (${names}) ORDER BY Name`,
                true
            );
            expect(classes.map((row) => row.Name).sort(), 'Every live class is deployed').toEqual(
                [...LIVE_CLASSES].sort()
            );
            for (const row of classes) {
                expect(row.Status, `${row.Name} is active`).toBe('Active');
            }

            // And Hours.sumHours answers "PW_Error_Not_Implemented" until HRS-014 builds it
            // (proved in PW_ContractStandInsTest; see the header). Its neighbour getHoursTotals takes the
            // range the contract added and answers the same totals, the range fields blank.
            const people = await query<{ Id: string }>(api, 'SELECT Id FROM Contact ORDER BY Id LIMIT 3');
            test.fixme(people.length === 0, 'The org has no people yet: load the sample data (SET-017)');
            const contactIds = people.map((row) => row.Id);
            const without = await totals(api, { contactIds, range: null });
            const within = await totals(api, {
                contactIds,
                range: { startDate: '2026-01-01', endDate: '2026-12-31' }
            });
            expect(
                within.map((row) => row.lifetimeHours),
                'The same totals with a range'
            ).toEqual(without.map((row) => row.lifetimeHours));
            for (const row of within) {
                expect(row.rangeHours ?? null, 'Range hours stay blank until HRS-014').toBeNull();
                expect(row.rangeShifts ?? null, 'Range shifts stay blank until HRS-014').toBeNull();
            }
        }
    );
});
