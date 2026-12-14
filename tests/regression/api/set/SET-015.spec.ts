// Regression script for SET-015 (API, through the Apex REST resources): Seed: leaders in their groups, partner employees, and hours added up.
// Skeleton written by tools/generators/regression from the @card:SET-015 scenarios in
// score/acceptance/set.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).
//
// The runner seeds the org (npm run seed) before the scripts run; these read what the seed left, by
// its sample key (PW_Seed_Ref__c starts with "sd-").

import { test, expect } from '../../lib/fixtures.ts';
import type { OrgApi } from '../../../journeys/lib/org-auth.ts';

type Row = Record<string, unknown>;

async function soql(api: OrgApi, query: string): Promise<Row[]> {
    const rows: Row[] = [];
    let path: string | undefined = `/services/data/v${api.apiVersion}/query?q=${encodeURIComponent(query)}`;
    while (path !== undefined) {
        const response = await api.request.get(path);
        expect(response.ok(), `query ${query.slice(0, 60)}`).toBe(true);
        const body = (await response.json()) as { records: Row[]; nextRecordsUrl?: string };
        rows.push(...body.records);
        path = body.nextRecordsUrl;
    }
    return rows;
}

const SEEDED = "PW_Seed_Ref__c LIKE 'sd-%'";

function ageOn(birthdate: unknown, today: Date): number {
    const born = new Date(`${String(birthdate)}T00:00:00.000Z`);
    let age = today.getUTCFullYear() - born.getUTCFullYear();
    if (
        today.getUTCMonth() < born.getUTCMonth() ||
        (today.getUTCMonth() === born.getUTCMonth() && today.getUTCDate() < born.getUTCDate())
    ) {
        age -= 1;
    }
    return age;
}

test.describe('SET-015 Seed: leaders in their groups, partner employees, and hours added up', () => {
    test("The seed puts every group's leader in the group @card:SET-015", { tag: '@api' }, async ({ orgApi }) => {
        // Given a scratch org loaded with npm run seed
        const groups = await soql(orgApi, `SELECT Id, PW_Leader__c FROM PW_Volunteer_Group__c WHERE ${SEEDED}`);
        expect(groups.length).toBeGreaterThan(0);
        const leaders = await soql(
            orgApi,
            `SELECT PW_Volunteer_Group__c, PW_Contact__c FROM PW_Group_Member__c WHERE PW_Member_Type__c = 'Leader' AND PW_Volunteer_Group__r.${SEEDED}`
        );
        for (const group of groups.filter((row) => row['PW_Leader__c'] !== null)) {
            const rows = leaders.filter((row) => row['PW_Volunteer_Group__c'] === group['Id']);
            // Then every Volunteer Group with a Leader has a Group Member record for that Leader with Member Type "Leader"
            // And no group has a second Leader member
            expect(rows, `group ${String(group['Id'])}`).toHaveLength(1);
            expect(rows[0]?.['PW_Contact__c']).toBe(group['PW_Leader__c']);
        }
    });

    test('The seed gives each corporate partner a few employees @card:SET-015', { tag: '@api' }, async ({ orgApi }) => {
        // Given a scratch org loaded with npm run seed
        const partners = await soql(
            orgApi,
            `SELECT Id, PW_Partner_Contact__c FROM Account WHERE PW_Is_Corporate_Partner__c = true AND ${SEEDED}`
        );
        expect(partners.length).toBeGreaterThan(0);
        const ids = partners.map((row) => `'${String(row['Id'])}'`).join(',');
        const staff = await soql(orgApi, `SELECT Id, AccountId, Birthdate FROM Contact WHERE AccountId IN (${ids})`);
        const teams = await soql(
            orgApi,
            `SELECT Id, PW_Account__c, PW_Leader__c, (SELECT PW_Contact__c FROM PW_Members__r) FROM PW_Volunteer_Group__c WHERE PW_Group_Type__c = 'Company Team' AND PW_Account__c IN (${ids})`
        );
        const today = new Date();
        for (const partner of partners) {
            const people = staff.filter((row) => row['AccountId'] === partner['Id']);
            const peopleIds = new Set(people.map((row) => row['Id']));
            // Then every Account with Corporate Partner checked has 3 to 5 adult Contacts whose Account it is
            expect(people.length).toBeGreaterThanOrEqual(3);
            expect(people.length).toBeLessThanOrEqual(5);
            for (const person of people) {
                expect(ageOn(person['Birthdate'], today)).toBeGreaterThanOrEqual(18);
            }
            // And its Partner Contact is one of them
            expect(peopleIds.has(partner['PW_Partner_Contact__c'])).toBe(true);
            // And every Company Team group with that Account is led by, and made of, those employees
            for (const team of teams.filter((row) => row['PW_Account__c'] === partner['Id'])) {
                expect(peopleIds.has(team['PW_Leader__c'])).toBe(true);
                const members = (team['PW_Members__r'] as { records?: Row[] } | null)?.records ?? [];
                for (const member of members) {
                    expect(peopleIds.has(member['PW_Contact__c'])).toBe(true);
                }
            }
        }
    });

    test('The seed adds up hours after it loads @card:SET-015', { tag: '@api' }, async ({ orgApi }) => {
        // Given a scratch org loaded with npm run seed
        // Then Contacts with approved hours this year have Hours This Year above 0
        const worked = await soql(
            orgApi,
            `SELECT PW_Contact__c FROM PW_Assignment__c WHERE PW_Hours_Status__c = 'Approved' AND PW_Hours__c > 0 AND PW_Shift__r.PW_Start__c = THIS_YEAR AND PW_Contact__r.${SEEDED} GROUP BY PW_Contact__c`
        );
        expect(worked.length).toBeGreaterThan(0);
        const workedIds = worked.map((row) => `'${String(row['PW_Contact__c'])}'`).join(',');
        const totals = await soql(orgApi, `SELECT Id, PW_Hours_This_Year__c FROM Contact WHERE Id IN (${workedIds})`);
        for (const contact of totals) {
            expect(Number(contact['PW_Hours_This_Year__c'] ?? 0), String(contact['Id'])).toBeGreaterThan(0);
        }
        // And each Volunteer Group's Hours This Year is the sum of its members' Hours This Year
        const groups = await soql(
            orgApi,
            `SELECT Id, PW_Hours_This_Year__c, (SELECT PW_Contact__r.PW_Hours_This_Year__c FROM PW_Members__r) FROM PW_Volunteer_Group__c WHERE ${SEEDED}`
        );
        for (const group of groups) {
            const members = (group['PW_Members__r'] as { records?: Row[] } | null)?.records ?? [];
            const sum = members.reduce(
                (total, member) =>
                    total + Number((member['PW_Contact__r'] as Row | null)?.['PW_Hours_This_Year__c'] ?? 0),
                0
            );
            expect(Number(group['PW_Hours_This_Year__c'] ?? 0), String(group['Id'])).toBeCloseTo(sum, 2);
        }
    });
});
