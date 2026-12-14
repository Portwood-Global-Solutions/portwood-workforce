// Regression script for PRV-016 (API, through the Apex REST resources): Expense claims: priced and checked by Portwood, and never rewritten by hand.
// Skeleton written by tools/generators/regression from the @card:PRV-016 scenarios in
// score/acceptance/prv.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).
//
// The runner signs in as the org's admin, who stands in for "Casey Coordinator": the guard refuses
// a direct change from a coordinator and an admin alike. Claims come from the sample data only.
//
// What waits, and why:
// - A volunteer's claim is posted with a portal session. The sample data has no portal session and
//   the sign-in steps (IDN-001) are not scripted yet, so the guest steps wait as fixme; the Apex
//   tests (PW_ProviderSlotsStipendsServiceTest, PW_ProviderSlotsStipendsSystemTest) cover them.
// - Loading the sample data with the guard triggers on (PRV-015, PRV-016) needs SET-017, so the
//   steps that need a Submitted claim wait as fixme until it lands.

import type { APIResponse } from '@playwright/test';
import { expect, test } from '../../lib/fixtures.ts';
import type { OrgApi } from '../../../journeys/lib/org-auth.ts';

/** PW_Error_Prv_Portwood_Only in English (score/labels/errors-provider-slots.yaml). */
const PORTWOOD_ONLY = 'Only Portwood can change this. Use the Portwood screens instead.';
const NEEDS_SAMPLE_DATA =
    'No Submitted claim in the sample data: reloading it with the guard triggers on needs SET-017 (the scratch-only seed loader)';
const NEEDS_PORTAL_SESSION =
    'Needs a magic-link portal session: the sample data has none and the sign-in steps (IDN-001) are not scripted yet';

interface ClaimRow {
    Id: string;
    PW_Status__c: string;
    PW_Amount__c: number;
    PW_Spent_On__c: string;
}

interface SaveError {
    errorCode: string;
    message: string;
}

async function query<T>(api: OrgApi, soql: string): Promise<T[]> {
    const response = await api.request.get(`/services/data/v${api.apiVersion}/query`, { params: { q: soql } });
    const text = await response.text();
    expect(response.status(), `query answered: ${text.slice(0, 300)}`).toBe(200);
    return (JSON.parse(text) as { records: T[] }).records;
}

/** Saves a claim straight to the record through the REST sObject API, as a person would by hand. */
function saveByHand(api: OrgApi, claimId: string, fields: object): Promise<APIResponse> {
    return api.request.patch(`/services/data/v${api.apiVersion}/sobjects/PW_Expense_Claim__c/${claimId}`, {
        data: fields
    });
}

async function expectPortwoodOnly(response: APIResponse, what: string): Promise<void> {
    const text = await response.text();
    expect(response.status(), `${what}: ${text.slice(0, 300)}`).toBe(400);
    const errors = JSON.parse(text) as SaveError[];
    expect(errors[0]?.errorCode, what).toBe('FIELD_CUSTOM_VALIDATION_EXCEPTION');
    expect(errors[0]?.message, what).toBe(PORTWOOD_ONLY);
}

test.describe('PRV-016 Expense claims: priced and checked by Portwood, and never rewritten by hand', () => {
    test(
        'A portal login cannot approve or re-price its own claim @card:PRV-016',
        { tag: '@api' },
        async ({ orgApi: api }) => {
            // Tags: @card:PRV-016 @api @op:ProviderSlots.submitMyExpenseClaim @guest @negative @security
            // Given Portwood Settings Stipends On is checked
            // And "Ava Reed" is a portal login (large org mode) with a Submitted Expense Claim "EXP-1" for 12.00
            // When "Ava Reed" updates "EXP-1" through the UI API with Status "Approved" and Amount 5000.00
            // Then the update is refused, and "EXP-1" keeps Status "Submitted" and Amount 12.00
            // When "Ava Reed" creates an Expense Claim through the UI API
            // Then the create is refused for lack of access
            // The UI API checks the login's object access, so the portal login's access is read from the
            // org: neither its group, its membership set, nor the site guest may create or edit a claim.
            const portalSets = (
                await query<{ PermissionSetId: string }>(
                    api,
                    'SELECT PermissionSetId FROM PermissionSetGroupComponent ' +
                        "WHERE PermissionSetGroup.DeveloperName = 'PW_Volunteer_Portal'"
                )
            ).map((component) => component.PermissionSetId);
            expect(portalSets.length, 'The portal group is there').toBeGreaterThan(0);
            const sets = portalSets.map((id) => `'${id}'`).join(',');
            const writers = await query<{ Parent: { Name: string } }>(
                api,
                "SELECT Parent.Name FROM ObjectPermissions WHERE SobjectType = 'PW_Expense_Claim__c' " +
                    `AND (ParentId IN (${sets}) OR Parent.Name = 'PW_Portal_Member' OR Parent.Profile.UserType = 'Guest') ` +
                    'AND (PermissionsCreate = true OR PermissionsEdit = true OR PermissionsDelete = true)'
            );
            expect(
                writers.map((grant) => grant.Parent.Name),
                'A portal login may not create, edit, or delete a claim'
            ).toEqual([]);
            const fieldWriters = await query<{ Field: string }>(
                api,
                "SELECT Field FROM FieldPermissions WHERE SobjectType = 'PW_Expense_Claim__c' AND PermissionsEdit = true " +
                    `AND (ParentId IN (${sets}) OR Parent.Name = 'PW_Portal_Member' OR Parent.Profile.UserType = 'Guest')`
            );
            expect(
                fieldWriters.map((grant) => grant.Field),
                'Nor edit any of its fields'
            ).toEqual([]);

            // And a coordinator who saves Status "Approved" or a new Date on "EXP-1" straight to the record is refused with "PW_Error_Prv_Portwood_Only"
            const [claim] = await query<ClaimRow>(
                api,
                'SELECT Id, PW_Status__c, PW_Amount__c, PW_Spent_On__c FROM PW_Expense_Claim__c ' +
                    "WHERE PW_Status__c = 'Submitted' ORDER BY CreatedDate LIMIT 1"
            );
            test.fixme(claim === undefined, NEEDS_SAMPLE_DATA);
            await expectPortwoodOnly(await saveByHand(api, claim.Id, { PW_Status__c: 'Approved' }), 'Status');
            const earlier = new Date(Date.parse(claim.PW_Spent_On__c) - 86_400_000).toISOString().slice(0, 10);
            await expectPortwoodOnly(await saveByHand(api, claim.Id, { PW_Spent_On__c: earlier }), 'Date');
            const [after] = await query<ClaimRow>(
                api,
                `SELECT Id, PW_Status__c, PW_Amount__c, PW_Spent_On__c FROM PW_Expense_Claim__c WHERE Id = '${claim.Id}'`
            );
            expect(after, 'Unchanged').toEqual(claim);
        }
    );

    // NEEDS_PORTAL_SESSION (see the header).
    test.fixme(
        'Mileage is always priced by Portwood, and needs a rule in effect on its date @card:PRV-016',
        { tag: '@api' },
        async () => {
            // Tags: @card:PRV-016 @api @op:ProviderSlots.submitMyExpenseClaim @guest @negative @security
            // Given Portwood Settings Stipends On is checked
            // And a Stipend Rule "Driver mileage" with Paid By "Per Mile", Rate 0.50, and Effective From the first day of last month
            // And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
            // When "Ava Reed" posts to portwood/v1/provider-slots/submitMyExpenseClaim a Mileage claim for yesterday with miles 10 and amount 5000
            // Then the claim is saved with Amount 5.00
            // When "Ava Reed" posts a Mileage claim dated before the rule's Effective From
            // Then the answer is HTTP 400 with "PW_Error_Prv_No_Mileage_Rule", and nothing is saved
            // When "Ava Reed" posts a claim dated January 1 two years ago, or tomorrow, or with miles 501
            // Then each answer is HTTP 400 with "PW_Error_Validation", and nothing is saved
            expect(NEEDS_PORTAL_SESSION).toBeTruthy();
        }
    );

    // NEEDS_PORTAL_SESSION (see the header).
    test.fixme(
        'A receipt must really be an image or a PDF, and claims are rate limited @card:PRV-016',
        { tag: '@api' },
        async () => {
            // Tags: @card:PRV-016 @api @op:ProviderSlots.submitMyExpenseClaim @guest @negative @security
            // Given Portwood Settings Stipends On is checked
            // And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
            // When "Ava Reed" posts a Supplies claim for 20.00 with a receipt "receipt.jpg" whose bytes are plain text
            // Then the answer is HTTP 400 with "PW_Error_Validation", and no claim or file is saved
            // When "Ava Reed" posts a Supplies claim for 20.00 with a real JPEG named "../../evil<script>.jpg"
            // Then the claim is saved, and its file's title is "Receipt" and the claim number
            // When "Ava Reed" posts 10 more claims today
            // Then the 11th answer is HTTP 429 with "PW_Error_Rate_Limited", and nothing is saved for it
            expect(NEEDS_PORTAL_SESSION).toBeTruthy();
        }
    );

    // NEEDS_SAMPLE_DATA (see the header): two Submitted claims for one person, and the yearly limit set.
    test.fixme('The yearly limit counts approved claims not yet paid @card:PRV-016', { tag: '@api' }, async () => {
        // Tags: @card:PRV-016 @api @op:ProviderSlots.decideExpenseClaims @negative
        // Given Portwood Settings Yearly Stipend Limit is 500.00
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And "Ava Reed" has two Submitted Expense Claims this year, "EXP-2" and "EXP-3", for 400.00 each
        // When "Casey Coordinator" calls ProviderSlots.decideExpenseClaims to approve "EXP-2" with no note
        // Then "EXP-2" is Approved
        // When "Casey Coordinator" calls ProviderSlots.decideExpenseClaims to approve "EXP-3" with no note
        // Then that row fails with "PW_Error_Prv_Needs_Note", because "EXP-2" counts toward this year though it is not paid yet
        // And an Approved claim dated last December counts toward last year's total, not this year's
        expect(NEEDS_SAMPLE_DATA).toBeTruthy();
    });

    // NEEDS_SAMPLE_DATA (see the header): a person paid this year with a Submitted claim.
    test.fixme('Rejecting a claim never needs a note @card:PRV-016', { tag: '@api' }, async () => {
        // Tags: @card:PRV-016 @api @op:ProviderSlots.decideExpenseClaims
        // Given Portwood Settings Yearly Stipend Limit is 500.00
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And "Ava Reed" was paid 600.00 this year and has a Submitted Expense Claim "EXP-4" for 20.00
        // When "Casey Coordinator" calls ProviderSlots.decideExpenseClaims to reject "EXP-4" with no note
        // Then "EXP-4" has Status "Rejected", and the row succeeds
        expect(NEEDS_SAMPLE_DATA).toBeTruthy();
    });
    test.fixme(
        'A receipt sent through the real portal site is saved on its claim @card:PRV-016',
        { tag: '@api' },
        async () => {
            // Given Portwood Settings Stipends On is checked
            // And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
            // When "Ava Reed" posts a Supplies claim for 20.00 with a real JPEG receipt through the real portal site (the site's address and its API path)
            // Then the answer is HTTP 200 with the claim, not HTTP 500
            // And the claim's Receipt File ID is the ContentDocument linked to the claim, and its title is "Receipt" and the claim number
        }
    );
});
