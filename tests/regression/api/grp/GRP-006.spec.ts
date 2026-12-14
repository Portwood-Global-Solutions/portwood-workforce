// Regression script for GRP-006 (API, through the Apex REST resources): Track required service hours.
// Skeleton written by tools/generators/regression from the @card:GRP-006 scenarios in
// score/acceptance/grp.feature; filled in by GRP-010. The API half of each scenario: the calls the
// Required hours screen makes, as Casey Coordinator. The screen itself is not built yet, so its UI
// script keeps its fixme. See groups.ts beside this file.

import { expect, test } from '../../lib/fixtures.ts';
import {
    count,
    daysFromToday,
    expectRefused,
    hours,
    ok,
    person,
    requirement,
    staff,
    type RequirementView
} from './groups.ts';

test.describe('GRP-006 Track required service hours', () => {
    test('A coordinator sets a 40-hour school target @card:GRP-006', { tag: '@api' }, async ({ asPersona, orgApi }) => {
        // Tags: @card:GRP-006 @api @ui @op:Groups.saveServiceRequirement
        const casey = await asPersona('Casey Coordinator');
        const jordan = await person(casey.api, 'Jordan Lee');
        // When the coordinator picks Jordan, the type School, 40 hours, and a due date 60 days from today, and publishes
        const saved = await requirement(casey, jordan, 'School', 40, daysFromToday(60));
        // Then a Service Requirement for Jordan with Type "School" and Target Hours 40 exists
        expect(
            await count(
                orgApi,
                `SELECT Id FROM PW_Service_Requirement__c WHERE PW_Contact__c = '${jordan}' AND PW_Requirement_Type__c = 'School' AND PW_Target_Hours__c = 40`
            )
        ).toBe(1);
        // And the Required hours list shows Jordan at 0 of 40 hours
        const rows = await ok<RequirementView[]>(
            await staff(casey, 'listServiceRequirements', { contactIds: [jordan] })
        );
        expect(rows.find((row) => row.requirementId === saved.requirementId)).toMatchObject({
            hoursDone: 0,
            targetHours: 40
        });
    });

    test('Progress counts only approved hours @card:GRP-006', { tag: '@api' }, async ({ asPersona, orgApi }) => {
        // Tags: @card:GRP-006 @api @ui @op:Groups.listServiceRequirements
        const casey = await asPersona('Casey Coordinator');
        // And "Jordan Lee" has a 40-hour School requirement with Approved 10 and 20 and Pending 5 tied to it
        const jordan = await requirement(casey, await person(casey.api, 'Jordan Lee'), 'School', 40);
        await hours(orgApi, jordan, [
            [10, 'Approved'],
            [20, 'Approved'],
            [5, 'Pending']
        ]);
        // When the coordinator opens the Required hours list
        const rows = await ok<RequirementView[]>(
            await staff(casey, 'listServiceRequirements', { contactIds: [jordan.contactId] })
        );
        // Then Jordan's row shows 30 of 40 hours, and the pending 5 hours are not counted
        expect(rows.find((row) => row.requirementId === jordan.requirementId)).toMatchObject({
            hoursDone: 30,
            targetHours: 40
        });
    });

    test('A finished requirement shows as met @card:GRP-006', { tag: '@api' }, async ({ asPersona, orgApi }) => {
        // Tags: @card:GRP-006 @api @ui @op:Groups.listServiceRequirements
        const casey = await asPersona('Casey Coordinator');
        // And "Sam Patel" has a "Court Ordered" requirement of 20 hours with 22 Approved hours tied to it
        const sam = await requirement(casey, await person(casey.api, 'Sam Patel'), 'Court Ordered', 20);
        await hours(orgApi, sam, [[22, 'Approved']]);
        // When the coordinator opens the Required hours list
        const rows = await ok<RequirementView[]>(
            await staff(casey, 'listServiceRequirements', { contactIds: [sam.contactId] })
        );
        // Then Sam's row shows status "Met"
        expect(rows.find((row) => row.requirementId === sam.requirementId)).toMatchObject({
            hoursDone: 22,
            letterReady: true,
            status: 'Met'
        });
    });

    test(
        'The required hours screen explains a missing target @card:GRP-006',
        { tag: '@api' },
        async ({ asPersona, orgApi }) => {
            // Tags: @card:GRP-006 @api @ui @op:Groups.saveServiceRequirement @negative
            const casey = await asPersona('Casey Coordinator');
            const jordan = await person(casey.api, 'Jordan Lee');
            // When the coordinator makes a new requirement for "Jordan Lee" with no target hours and clicks the blue button
            const response = await staff(casey, 'saveServiceRequirement', {
                draft: { contactId: jordan, kind: 'School', dueDate: daysFromToday(60) }
            });
            // Then the answer carries "PW_Error_Validation" in plain words, and no Service Requirement is created
            await expectRefused(response, 400, 'PW_Error_Validation');
            expect(
                await count(orgApi, `SELECT Id FROM PW_Service_Requirement__c WHERE PW_Contact__c = '${jordan}'`)
            ).toBe(0);
        }
    );
});
