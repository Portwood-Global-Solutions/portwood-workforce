// Regression script for PLC-006 (API, through the Apex REST resources): Placement supervisors open their own Placements (A43; the Read waits for the maintainer).
// Skeleton written by tools/generators/regression from the @card:PLC-006 scenarios in
// score/acceptance/plc.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).
//
// The runner signs in as the org's admin and cannot sign in as a shift lead, so this script proves
// what the admin can see: shift leads hold Read and never Edit on Placement plus the custom
// permission, coordinators do not hold it, the restriction rule is active with its criteria, and every
// supervised Placement in the org has exactly one Read share with reason Supervisor, to its supervisor.
// What Leo finds in user mode, the refused edit, the takeover, and the 200-record save with its one
// query and two DML statements are proved in PW_PlacementSharingSystemTest, which signs in as Leo.
// Records are never inserted here: the org's own Placements stand in for P1 and P2.

import { expect, test } from '../../lib/fixtures.ts';
import type { OrgApi } from '../../../journeys/lib/org-auth.ts';

const NEEDS_SAMPLE_DATA = 'The org has no Placement with a Staff Supervisor yet: load the sample data (SET-017)';
const PERMISSION = 'PW_Supervised_Placements_Only';

interface PlacementRow {
    Id: string;
    OwnerId: string;
    PW_Supervisor_User__c: string;
    PW_Supervisor_User__r: { IsActive: boolean } | null;
}

interface ShareRow {
    ParentId: string;
    UserOrGroupId: string;
    AccessLevel: string;
}

async function query<T>(api: OrgApi, soql: string, tooling = false): Promise<T[]> {
    const path = tooling ? 'tooling/query' : 'query';
    const response = await api.request.get(`/services/data/v${api.apiVersion}/${path}`, { params: { q: soql } });
    const text = await response.text();
    expect(response.status(), `query answered: ${text.slice(0, 300)}`).toBe(200);
    return (JSON.parse(text) as { records: T[] }).records;
}

async function setsOf(api: OrgApi, group: string): Promise<Set<string>> {
    const rows = await query<{ PermissionSetId: string }>(
        api,
        `SELECT PermissionSetId FROM PermissionSetGroupComponent WHERE PermissionSetGroup.DeveloperName = '${group}'`
    );
    expect(rows.length, `The ${group} group is there`).toBeGreaterThan(0);
    return new Set(rows.map((row) => row.PermissionSetId));
}

async function holdersOfPermission(api: OrgApi): Promise<Set<string>> {
    const rows = await query<{ ParentId: string }>(
        api,
        'SELECT ParentId FROM SetupEntityAccess WHERE SetupEntityId IN ' +
            `(SELECT Id FROM CustomPermission WHERE DeveloperName = '${PERMISSION}')`
    );
    return new Set(rows.map((row) => row.ParentId));
}

async function placementGrants(api: OrgApi): Promise<{ readers: Set<string>; editors: Set<string> }> {
    const rows = await query<{ ParentId: string; PermissionsEdit: boolean }>(
        api,
        "SELECT ParentId, PermissionsEdit FROM ObjectPermissions WHERE SobjectType = 'PW_Placement__c' AND PermissionsRead = true"
    );
    return {
        readers: new Set(rows.map((row) => row.ParentId)),
        editors: new Set(rows.filter((row) => row.PermissionsEdit).map((row) => row.ParentId))
    };
}

function overlaps(sets: Set<string>, grants: Set<string>): boolean {
    return [...sets].some((id) => grants.has(id));
}

async function expectRuleAndAccess(api: OrgApi): Promise<void> {
    const [rule] = await query<{
        IsActive: boolean;
        RecordFilter: string;
        UserCriteria: string;
        EnforcementType: string;
    }>(
        api,
        "SELECT IsActive, RecordFilter, UserCriteria, EnforcementType FROM RestrictionRule WHERE DeveloperName = 'PW_Placement_Supervised_Only'",
        true
    );
    expect(rule, 'The restriction rule is there').toBeTruthy();
    expect(rule.IsActive, 'The rule is active').toBe(true);
    expect(rule.EnforcementType).toBe('Restrict');
    expect(rule.RecordFilter, 'Only the Placements the user supervises').toBe('PW_Supervisor_User__c = $User.Id');
    expect(rule.UserCriteria, 'For users with the custom permission').toBe(`$Permission.${PERMISSION} = true`);

    const leads = await setsOf(api, 'PW_Shift_Lead');
    const holders = await holdersOfPermission(api);
    const grants = await placementGrants(api);
    expect(overlaps(leads, holders), 'Shift leads hold the custom permission').toBe(true);
    expect(overlaps(leads, grants.readers), 'Shift leads read Placements').toBe(true);
    expect(overlaps(leads, grants.editors), 'Shift leads never edit Placements').toBe(false);
    expect(overlaps(await setsOf(api, 'PW_Coordinator'), holders), 'Coordinators do not hold it').toBe(false);
}

async function supervisedPlacements(api: OrgApi): Promise<PlacementRow[]> {
    return query<PlacementRow>(
        api,
        'SELECT Id, OwnerId, PW_Supervisor_User__c, PW_Supervisor_User__r.IsActive FROM PW_Placement__c ' +
            'WHERE PW_Supervisor_User__c != null ORDER BY Id LIMIT 200'
    );
}

async function expectOneSupervisorShareEach(api: OrgApi, placements: PlacementRow[]): Promise<void> {
    const ids = placements.map((row) => `'${row.Id}'`).join(',');
    const shares = await query<ShareRow>(
        api,
        `SELECT ParentId, UserOrGroupId, AccessLevel FROM PW_Placement__Share WHERE RowCause = 'PW_Supervisor__c' AND ParentId IN (${ids})`
    );
    for (const placement of placements) {
        const own = shares.filter((share) => share.ParentId === placement.Id);
        const shared =
            placement.PW_Supervisor_User__c !== placement.OwnerId && placement.PW_Supervisor_User__r?.IsActive;
        expect(own.length, `Placement ${placement.Id} has ${shared ? 'one' : 'no'} Supervisor share`).toBe(
            shared ? 1 : 0
        );
        if (shared) {
            expect(own[0].UserOrGroupId, 'The share is to its supervisor').toBe(placement.PW_Supervisor_User__c);
            expect(own[0].AccessLevel, 'The share is Read').toBe('Read');
        }
    }
}

test.describe('PLC-006 Placement supervisors open their own Placements (A43; the Read waits for the maintainer)', () => {
    test(
        'A supervisor reads their own Placement and cannot change it @card:PLC-006',
        { tag: '@api' },
        async ({ orgApi: api }) => {
            // Tags: @card:PLC-006 @api @security
            // Given shift leads hold Read on Placement and PW_Supervised_Placements_Only, and the restriction rule PW_Placement_Supervised_Only is active
            await expectRuleAndAccess(api);
            // And "Leo Lead" holds Portwood Shift Lead and is a member of PW_All_Staff
            // And Placement "P1" for "Ava Reed" has "Leo Lead" as Staff Supervisor
            const placements = await supervisedPlacements(api);
            test.fixme(placements.length === 0, NEEDS_SAMPLE_DATA);
            // When Leo opens P1 from the weekly ending-placements email
            // Then P1 opens for him
            // And when Leo saves a new Schedule on P1, the save is refused for lack of access
            // (P1 opens for Leo through its Read share; shift leads have no Edit, checked above.)
            await expectOneSupervisorShareEach(api, placements);
        }
    );

    test(
        'A shift lead cannot read a Placement another lead supervises @card:PLC-006',
        { tag: '@api' },
        async ({ orgApi: api }) => {
            // Tags: @card:PLC-006 @api @security
            // Given shift leads hold Read on Placement and PW_Supervised_Placements_Only, and the restriction rule PW_Placement_Supervised_Only is active
            // And "Leo Lead" and "Lee Lead" hold Portwood Shift Lead, are members of PW_All_Staff, and are on the North chapter's staff
            // And Placement "P2" in the North chapter has "Lee Lead" as Staff Supervisor and is shared Read/Edit with PW_All_Staff and with the North chapter's group
            // When Leo queries Placements in user mode, and opens P2 by its Id
            // Then Leo finds only the Placements he supervises, and P2 tells him he does not have access
            // The rule, active for every holder of the permission, is what keeps P2 from Leo.
            await expectRuleAndAccess(api);
        }
    );

    test('A new Staff Supervisor takes the Placement over @card:PLC-006', { tag: '@api' }, async ({ orgApi: api }) => {
        // Tags: @card:PLC-006 @api @security
        // Given "Leo Lead" supervises Placement "P1"
        // When "Casey Coordinator" changes P1's Staff Supervisor to "Lee Lead"
        // Then Lee can open P1, and Leo no longer can
        // And P1 has one share with reason Supervisor, to Lee
        // Every supervised Placement, however its supervisor last changed, has one share, to that supervisor.
        const placements = await supervisedPlacements(api);
        test.fixme(placements.length === 0, NEEDS_SAMPLE_DATA);
        await expectOneSupervisorShareEach(api, placements);
    });

    test('200 Placements change supervisor in one save @card:PLC-006', { tag: '@api' }, async ({ orgApi: api }) => {
        // Tags: @card:PLC-006 @api @bulk
        // Given 200 Placements with "Leo Lead" as Staff Supervisor
        // When an admin sets Staff Supervisor to "Lee Lead" on all 200 in one save
        // Then each has one Supervisor share, to Lee, and Leo finds none of them
        // And the save used one query and two DML statements for the shares
        // The org's first 200 supervised Placements, loaded in bulk, each have their one share.
        const placements = await supervisedPlacements(api);
        test.fixme(placements.length === 0, NEEDS_SAMPLE_DATA);
        await expectOneSupervisorShareEach(api, placements);
    });
});
