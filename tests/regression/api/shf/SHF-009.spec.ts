// Regression script for SHF-009 (API, through the Apex REST resources): Shift generation service: locations.
// Scenarios: the @card:SHF-009 scenarios in score/acceptance/shf.feature. Written apart from the code
// for SHF-008, from the listLocations contract and the scenarios.
//
// Data: no staff operation makes a location, so the scripts list the locations the runner's sample
// data loads (Main Warehouse, Eastside Pantry, and the rest) and check the answer against the same
// records read through the REST query API. The exact three-location and 200-location cases, and the
// in-org limits (SOQL, DML, CPU), are covered by PW_ShiftGenerationLocationsServiceTest.

import { apexRest, expect, test } from '../../lib/fixtures.ts';
import type { OrgApi } from '../../../journeys/lib/org-auth.ts';

interface LocationSummary {
    locationId: string;
    name: string;
    active: boolean;
}

interface LocationRecord {
    Id: string;
    Name: string;
    PW_Active__c: boolean;
    PW_Chapter__c: string | null;
}

/** Lists the locations through the Console's listLocations operation. */
async function listLocations(api: OrgApi, chapterId: string | null): Promise<LocationSummary[]> {
    const response = await api.request.post(apexRest('console/shift-generation/listLocations'), {
        data: { chapterId }
    });
    const text = await response.text();
    expect(response.status(), `listLocations answered: ${text.slice(0, 300)}`).toBe(200);
    return JSON.parse(text) as LocationSummary[];
}

/** Reads every location through the REST query API, to check the answer against. */
async function locationRecords(api: OrgApi): Promise<LocationRecord[]> {
    const soql = 'SELECT Id, Name, PW_Active__c, PW_Chapter__c FROM PW_Location__c LIMIT 2000';
    const response = await api.request.get(`/services/data/v${api.apiVersion}/query`, { params: { q: soql } });
    expect(response.status(), `query answered: ${(await response.text()).slice(0, 300)}`).toBe(200);
    return ((await response.json()) as { records: LocationRecord[] }).records;
}

/** The 15-character form of an Id, so 15- and 18-character Ids compare equal. */
function short(id: string): string {
    return id.slice(0, 15);
}

/** Checks the order: active ones first, then by name, as the org sorts names (case does not matter). */
function expectActiveFirstThenByName(places: LocationSummary[]): void {
    for (let index = 1; index < places.length; index++) {
        const before = places[index - 1];
        const after = places[index];
        const where = `"${before.name}" then "${after.name}"`;
        expect(before.active || !after.active, `active ones first: ${where}`).toBe(true);
        if (before.active === after.active) {
            const order = before.name.localeCompare(after.name, 'en', { sensitivity: 'base' });
            expect(order, `by name: ${where}`).toBeLessThanOrEqual(0);
        }
    }
}

test.describe('SHF-009 Shift generation service: locations', () => {
    test(
        'Locations to pick from, active ones first and then by name @card:SHF-009',
        { tag: '@api' },
        async ({ orgApi }) => {
            // Given a coordinator (the runner signs in with the PW_Admin group, which holds Coordinator access)
            // And the sample data's locations, such as "Main Warehouse" and "Eastside Pantry"
            const records = await locationRecords(orgApi);
            expect(records.length, 'the sample data loads locations').toBeGreaterThan(0);

            // When the coordinator lists the locations
            const places = await listLocations(orgApi, null);

            // Then the answer has every location, active ones first and then by name
            expect(places.map((place) => short(place.locationId)).sort()).toEqual(
                records.map((record) => short(record.Id)).sort()
            );
            expectActiveFirstThenByName(places);
            // And each location's active flag matches the record, so inactive ones are marked, not left out
            const activeById = new Map(records.map((record) => [short(record.Id), record.PW_Active__c === true]));
            for (const place of places) {
                expect(place.active, `"${place.name}" active`).toBe(activeById.get(short(place.locationId)));
            }
            // And each LocationSummary has only locationId, name, and active
            for (const place of places) {
                expect(Object.keys(place).sort()).toEqual(['active', 'locationId', 'name']);
            }
        }
    );

    test('Locations filtered to one chapter @card:SHF-009', { tag: '@api' }, async ({ orgApi }) => {
        // Given a coordinator
        // And the sample data's locations, some of them in a chapter
        const records = await locationRecords(orgApi);
        const chapterIds = [...new Set(records.map((record) => record.PW_Chapter__c).filter((id) => id !== null))];

        // When the coordinator lists the locations for each chapter
        for (const chapterId of chapterIds) {
            const places = await listLocations(orgApi, chapterId);
            // Then the answer is exactly that chapter's locations, in the same order
            const expected = records.filter((record) => record.PW_Chapter__c === chapterId);
            expect(places.map((place) => short(place.locationId)).sort()).toEqual(
                expected.map((record) => short(record.Id)).sort()
            );
            expectActiveFirstThenByName(places);
        }

        // And a chapter Id that matches no chapter gives an empty list, not an error
        expect(await listLocations(orgApi, 'a00000000000000AAA')).toEqual([]);
    });

    test('Listing 200 locations stays within budget @card:SHF-009', { tag: '@api' }, async ({ orgApi }) => {
        // Given a coordinator
        // And every location the org has (the sample data loads a few; the 200-location case runs in the
        // Apex test, because no staff operation makes locations)
        const records = await locationRecords(orgApi);

        // When the coordinator lists the locations
        const started = Date.now();
        const places = await listLocations(orgApi, null);
        const took = Date.now() - started;

        // Then the answer has every location, sorted, in one call
        expect(places).toHaveLength(records.length);
        expectActiveFirstThenByName(places);
        // And the call stays within its budget (measured inside the org by the Apex test; from outside,
        // the round trip, network included, stays well under the 10-second synchronous limit)
        expect(took).toBeLessThan(10_000);
    });
});
