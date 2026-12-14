// Regression script for GRP-008 (API, through the Apex REST resources): Track hours for school or court.
// Skeleton written by tools/generators/regression from the @card:GRP-008 scenarios in
// score/acceptance/grp.feature; filled in by GRP-010. The API half of each scenario: the portal
// calls the Required hours page makes, through the real portal site. The page itself is not built
// yet, so its UI script keeps its fixme. See groups.ts beside this file. As in GRP-003, the scenario
// that needs a document provider fails until PLT-009's PW_PdfDocumentProvider is in the package.

import { expect, test } from '../../lib/fixtures.ts';
import { portalSession } from '../../lib/portalSession.ts';
import { count, expectRefused, hours, ok, person, requirement, type RequirementView } from './groups.ts';

test.describe('GRP-008 Track hours for school or court', () => {
    test('A student sees 30 of 40 hours done @card:GRP-008', { tag: '@api' }, async ({ asPersona, guest, orgApi }) => {
        // Tags: @card:GRP-008 @api @ui @op:Groups.listMyServiceRequirements @guest
        const casey = await asPersona('Casey Coordinator');
        // Given "Jordan Lee" has a "School" requirement of 40 hours with 30 Approved hours tied to it, signed in
        const jordan = await requirement(casey, await person(casey.api, 'Jordan Lee'), 'School', 40);
        await hours(orgApi, jordan, [[30, 'Approved']]);
        const session = await portalSession(guest, jordan.contactId);
        // When Jordan clicks Required hours
        const rows = await ok<RequirementView[]>(await session.post('groups/listMyServiceRequirements'));
        // Then the page shows 30 of 40 hours done, and the Ask for a letter button is not offered (letterReady false)
        expect(rows).toEqual([expect.objectContaining({ hoursDone: 30, targetHours: 40, letterReady: false })]);
    });

    test(
        'A finished requirement can ask for a letter @card:GRP-008',
        { tag: '@api' },
        async ({ asPersona, guest, orgApi }) => {
            // Tags: @card:GRP-008 @api @ui @op:Groups.listMyServiceRequirements @op:Groups.requestVerificationLetter @guest
            const casey = await asPersona('Casey Coordinator');
            // Given 40 Approved hours on a 40-hour School requirement, a document provider installed, and Jordan signed in
            const jordan = await requirement(casey, await person(casey.api, 'Jordan Lee'), 'School', 40);
            await hours(orgApi, jordan, [[40, 'Approved']]);
            const session = await portalSession(guest, jordan.contactId);
            const [row] = await ok<RequirementView[]>(await session.post('groups/listMyServiceRequirements'));
            expect(row.letterReady).toBe(true);
            // When Jordan taps Ask for a letter
            const result = await ok<{
                requirement: RequirementView;
                letter: { mimeType: string; contentBase64: string };
            }>(await session.post('groups/requestVerificationLetter', { requirementId: jordan.requirementId }));
            // Then the page has the letter PDF from the answer to save, and the requirement shows status "Met"
            expect(result.letter.mimeType).toBe('application/pdf');
            expect(result.letter.contentBase64.length).toBeGreaterThan(0);
            expect(result.requirement.status).toBe('Met');
        }
    );

    test(
        'A letter request before the target is met is refused @card:GRP-008',
        { tag: '@api' },
        async ({ asPersona, guest, orgApi }) => {
            // Tags: @card:GRP-008 @api @ui @op:Groups.requestVerificationLetter @guest @negative
            const casey = await asPersona('Casey Coordinator');
            // Given 30 Approved and 10 Pending hours on a 40-hour requirement, with the page open
            const jordan = await requirement(casey, await person(casey.api, 'Jordan Lee'), 'School', 40);
            await hours(orgApi, jordan, [
                [30, 'Approved'],
                [10, 'Pending']
            ]);
            const session = await portalSession(guest, jordan.contactId);
            // When the letter request is sent for that requirement anyway
            const response = await session.post('groups/requestVerificationLetter', {
                requirementId: jordan.requirementId
            });
            // Then the answer carries "PW_Error_Grp_No_Letter_Yet" in plain words, and no letter is made
            await expectRefused(response, 400, 'PW_Error_Grp_No_Letter_Yet');
            expect(
                await count(
                    orgApi,
                    `SELECT Id FROM ContentVersion WHERE FirstPublishLocationId = '${jordan.requirementId}'`
                )
            ).toBe(0);
        }
    );

    test(
        'The required hours page explains a missing document provider @card:GRP-008',
        { tag: '@api' },
        async ({ asPersona, guest, orgApi }) => {
            // Tags: @card:GRP-008 @api @ui @op:Groups.requestVerificationLetter @guest @negative
            const casey = await asPersona('Casey Coordinator');
            // Given 40 Approved hours, and no document provider installed (the setting names a class not in the org)
            expect(await count(orgApi, "SELECT Id FROM ApexClass WHERE Name = 'PW_PdfDocumentProvider'")).toBe(0);
            const jordan = await requirement(casey, await person(casey.api, 'Jordan Lee'), 'School', 40);
            await hours(orgApi, jordan, [[40, 'Approved']]);
            const session = await portalSession(guest, jordan.contactId);
            // When Jordan taps Ask for a letter
            const response = await session.post('groups/requestVerificationLetter', {
                requirementId: jordan.requirementId
            });
            // Then the answer carries "PW_Error_Rec_No_Document_Provider" in plain words
            await expectRefused(response, 400, 'PW_Error_Rec_No_Document_Provider');
        }
    );
});
