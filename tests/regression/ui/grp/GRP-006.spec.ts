// Regression script for GRP-006 (UI, through the screens): Track required service hours.
// Skeleton written by tools/generators/regression from the @card:GRP-006 scenarios in
// score/acceptance/grp.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('GRP-006 Track required service hours', () => {
    test.fixme('A coordinator sets a 40-hour school target @card:GRP-006', { tag: '@ui' }, async () => {
        // Tags: @card:GRP-006 @api @ui @op:Groups.saveServiceRequirement
        // Given a coordinator in the Console
        // And a volunteer "Jordan Lee"
        // When the coordinator opens Groups, clicks Required hours, clicks New, picks Jordan, the type School, 40 hours, and a due date 60 days from today, and clicks Publish on the review step
        // Then a Service Requirement for Jordan with Type "School" and Target Hours 40 exists
        // And the Required hours list shows Jordan at 0 of 40 hours
    });

    test.fixme('Progress counts only approved hours @card:GRP-006', { tag: '@ui' }, async () => {
        // Tags: @card:GRP-006 @api @ui @op:Groups.listServiceRequirements
        // Given a coordinator in the Console
        // And "Jordan Lee" has a "School" requirement of 40 hours with Approved Time Entries of 10 and 20 hours and a Pending Time Entry of 5 hours tied to it
        // When the coordinator opens the Required hours list
        // Then Jordan's row shows 30 of 40 hours
        // And the pending 5 hours are not counted
    });

    test.fixme('A finished requirement shows as met @card:GRP-006', { tag: '@ui' }, async () => {
        // Tags: @card:GRP-006 @api @ui @op:Groups.listServiceRequirements
        // Given a coordinator in the Console
        // And "Sam Patel" has a "Court Ordered" requirement of 20 hours with 22 Approved hours tied to it
        // When the coordinator opens the Required hours list
        // Then Sam's row shows status "Met" in words and with an icon
    });

    test.fixme('The required hours screen explains a missing target @card:GRP-006', { tag: '@ui' }, async () => {
        // Tags: @card:GRP-006 @api @ui @op:Groups.saveServiceRequirement @negative
        // Given a coordinator in the Console
        // When the coordinator makes a new requirement for "Jordan Lee" with no target hours and clicks the blue button
        // Then the step shows the message for "PW_Error_Validation" in plain words next to Target Hours
        // And no Service Requirement is created
    });

    test.fixme('The required hours screen works by keyboard alone @card:GRP-006', { tag: '@ui' }, async () => {
        // Tags: @card:GRP-006 @ui @a11y
        // Given a coordinator in the Console with 200 Service Requirements made by the factory
        // When the coordinator makes a requirement using only the keyboard
        // Then every control is reached with Tab and shows a visible focus ring
        // And the list of 200 requirements is paged and sortable
        // And axe finds no WCAG 2.1 AA violations
    });
});
