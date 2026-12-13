// Regression script for IMP-003 (UI, through the screens): Choose what impact to count.
// Skeleton written by tools/generators/regression from the @card:IMP-003 scenarios in
// score/acceptance/imp.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('IMP-003 Choose what impact to count', () => {
    test.fixme('An admin adds a Meals served metric for one program @card:IMP-003', { tag: '@ui' }, async () => {
        // Tags: @card:IMP-003 @api @ui @op:Impact.saveMetric @op:Impact.listMetrics
        // Given an admin
        // And a Program "Food Pantry"
        // When the admin opens Impact metrics, adds "Meals Served" with unit "meals" for the program "Food Pantry", and clicks Save
        // Then the list shows "Meals Served" with unit "meals", Active, and a total of 0
        // And an Impact Metric "Meals Served" exists with Unit "meals", Program "Food Pantry", and Active true
    });

    test.fixme('A coordinator logs 120 meals for a shift @card:IMP-003', { tag: '@ui' }, async () => {
        // Tags: @card:IMP-003 @api @ui @op:Impact.logImpact
        // Given a coordinator
        // And an active Impact Metric "Meals Served"
        // And a Shift "Saturday Meal Pack" that ended yesterday
        // When the coordinator opens Impact metrics, clicks Log impact, picks "Meals Served" and "Saturday Meal Pack", enters 120, and clicks Save
        // Then the screen says the entry is saved and "Meals Served" shows 120 more this year
        // And an Impact Entry exists with Amount 120 for "Saturday Meal Pack"
    });

    test.fixme('A metric with entries cannot be deleted, only retired @card:IMP-003', { tag: '@ui' }, async () => {
        // Tags: @card:IMP-003 @api @ui @op:Impact.saveMetric @op:Impact.listMetrics
        // Given an admin
        // And an active Impact Metric "Pounds Sorted" with 3 Impact Entries
        // When the admin opens "Pounds Sorted" on Impact metrics and clicks Retire
        // Then the screen offers Retire and no Delete for a metric with entries
        // And saveMetric is called with active false, and the metric has Active false and all 3 entries still exist
        // And a coordinator has no Delete permission on Impact Metric, so the standard record page offers no Delete either
        // And the list shows "Pounds Sorted" as Retired with its total
    });

    test.fixme('Impact metrics shows a negative number error on the step @card:IMP-003', { tag: '@ui' }, async () => {
        // Tags: @card:IMP-003 @api @ui @op:Impact.logImpact @negative
        // Given a coordinator
        // And an active Impact Metric "Meals Served" and a retired Impact Metric "Pounds Sorted"
        // And the coordinator is logging "Meals Served" on Impact metrics
        // When the coordinator enters -5 and clicks Save
        // Then the step shows the message for "PW_Error_Imp_Negative_Value" in plain words next to the number
        // And the metric picker does not offer the retired "Pounds Sorted"
        // And no Impact Entry is created
    });

    test.fixme('Impact metrics works with the keyboard alone @card:IMP-003', { tag: '@ui' }, async () => {
        // Tags: @card:IMP-003 @ui @op:Impact.listMetrics @a11y
        // Given a coordinator
        // And 200 metrics in the fixtures
        // When the coordinator uses Impact metrics with only the keyboard
        // Then every control is reachable with visible focus and the list of 200 rows is paged and sorted
        // And axe finds no WCAG 2.1 AA violations
    });
});
