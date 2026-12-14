// Regression script for SET-017 (API, through the Apex REST resources): Seed: save guarded records past the guard, from scratch-only code.
// Skeleton written by tools/generators/regression from the @card:SET-017 scenarios in
// score/acceptance/set.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).
//
// The runner deploys force-app/scratch-only and seeds the org (npm run seed) before the scripts run.

import { readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';
import { test, expect } from '../../lib/fixtures.ts';
import type { OrgApi } from '../../../journeys/lib/org-auth.ts';

type Row = Record<string, unknown>;

const SEED_PATH = '/services/apexrest/portwood/seed/guarded';
const SEEDED = "PW_Seed_Ref__c LIKE 'sd-%'";

async function soql(api: OrgApi, query: string): Promise<Row[]> {
    const response = await api.request.get(`/services/data/v${api.apiVersion}/query?q=${encodeURIComponent(query)}`);
    expect(response.ok(), `query ${query.slice(0, 60)}`).toBe(true);
    return ((await response.json()) as { records: Row[] }).records;
}

function filesUnder(folder: string): string[] {
    return readdirSync(folder, { withFileTypes: true }).flatMap((entry) =>
        entry.isDirectory()
            ? ['node_modules', 'dist'].includes(entry.name)
                ? []
                : filesUnder(join(folder, entry.name))
            : [join(folder, entry.name)]
    );
}

test.describe('SET-017 Seed: save guarded records past the guard, from scratch-only code', () => {
    test(
        'The seed saves guarded records with their sampled statuses @card:SET-017',
        { tag: '@api' },
        async ({ orgApi, asPersona }) => {
            // Given a scratch org with Portwood and force-app/scratch-only deployed, including the triggers PW_BackgroundCheckGuard and PW_ExpenseClaimGuard
            const triggers = await soql(
                orgApi,
                "SELECT Name FROM ApexTrigger WHERE Name IN ('PW_BackgroundCheckGuard', 'PW_ExpenseClaimGuard') AND Status = 'Active'"
            );
            expect(triggers.map((row) => row['Name']).sort()).toEqual([
                'PW_BackgroundCheckGuard',
                'PW_ExpenseClaimGuard'
            ]);
            // When the maintainer runs npm run seed with --reset (the runner did)
            // Then the load finishes, and the Background Checks and Expense Claims keep their sampled statuses
            const checks = await soql(
                orgApi,
                `SELECT PW_Status__c, COUNT(Id) total FROM PW_Background_Check__c WHERE ${SEEDED} GROUP BY PW_Status__c`
            );
            expect(checks.some((row) => row['PW_Status__c'] !== 'Consent Needed')).toBe(true);
            const claims = await soql(
                orgApi,
                `SELECT PW_Status__c, COUNT(Id) total FROM PW_Expense_Claim__c WHERE ${SEEDED} GROUP BY PW_Status__c`
            );
            expect(claims.some((row) => row['PW_Status__c'] !== 'Submitted')).toBe(true);
            // And a staff user with the "Portwood Safety Officer" permission set group still cannot change a check's Status straight on the record
            const [check] = await soql(
                orgApi,
                `SELECT Id, PW_Status__c FROM PW_Background_Check__c WHERE ${SEEDED} AND PW_Status__c != 'Expired' LIMIT 1`
            );
            expect(check).toBeDefined();
            const sam = await asPersona('Sam Safety');
            const changed = await sam.api.request.patch(
                `/services/data/v${sam.api.apiVersion}/sobjects/PW_Background_Check__c/${String(check?.['Id'])}`,
                { data: { PW_Status__c: 'Expired' } }
            );
            expect(changed.ok()).toBe(false);
            const [after] = await soql(
                orgApi,
                `SELECT PW_Status__c FROM PW_Background_Check__c WHERE Id = '${String(check?.['Id'])}'`
            );
            expect(after?.['PW_Status__c']).toBe(check?.['PW_Status__c']);
        }
    );

    test(
        'Only the seed saves guarded records past the guard, and never from the package @card:SET-017',
        { tag: '@api' },
        async ({ orgApi, asPersona }) => {
            // Tags: @card:SET-017 @api @security
            // Given the scratch-only class PW_SeedGuardedRecords is in the org
            const classes = await soql(orgApi, "SELECT Id FROM ApexClass WHERE Name = 'PW_SeedGuardedRecords'");
            expect(classes).toHaveLength(1);
            const [person] = await soql(orgApi, `SELECT Id FROM Contact WHERE ${SEEDED} LIMIT 1`);
            const key = `sd-set017-${Date.now()}`;
            const body = {
                allOrNone: true,
                records: [
                    {
                        attributes: { type: 'PW_Background_Check__c' },
                        PW_Contact__c: person?.['Id'],
                        PW_Status__c: 'Clear',
                        PW_Seed_Ref__c: key
                    }
                ]
            };
            // When a staff user without Modify All Data posts Background Checks to it
            const casey = await asPersona('Casey Coordinator');
            const refused = await casey.api.request.post(SEED_PATH, { data: body });
            // Then the answer is 403 and nothing is saved
            expect(refused.status()).toBe(403);
            expect(
                await soql(orgApi, `SELECT Id FROM PW_Background_Check__c WHERE PW_Seed_Ref__c = '${key}'`)
            ).toHaveLength(0);
            // When an admin posts Contacts to it
            const contactKey = `sd-set017-contact-${Date.now()}`;
            const wrong = await orgApi.request.post(SEED_PATH, {
                data: {
                    allOrNone: true,
                    records: [{ attributes: { type: 'Contact' }, LastName: 'Seedtest', PW_Seed_Ref__c: contactKey }]
                }
            });
            // Then the answer is 400 and nothing is saved
            expect(wrong.status()).toBe(400);
            expect(await soql(orgApi, `SELECT Id FROM Contact WHERE PW_Seed_Ref__c = '${contactKey}'`)).toHaveLength(0);
            // And no file under force-app/core or force-app/portal holds PW_SeedGuardedRecords
            for (const root of ['force-app/core', 'force-app/portal']) {
                for (const file of filesUnder(root)) {
                    expect(readFileSync(file, 'latin1').includes('PW_SeedGuardedRecords'), file).toBe(false);
                }
            }
        }
    );
    test.fixme(
        'A fresh seed has background checks with and without consent @card:SET-017',
        { tag: '@api' },
        async () => {
            // Given a fresh scratch org with Portwood
            // When the maintainer runs npm run seed --reset
            // Then every Background Check past Consent Needed has an Authorization Form on the Background Check Form and an Authorized On 1 to 20 days ago
            // And at least one Consent Needed check has consent and at least one does not
            // And a safety officer can start checks for the Consent Needed checks with consent, and the others get the consent form first
        }
    );
});
