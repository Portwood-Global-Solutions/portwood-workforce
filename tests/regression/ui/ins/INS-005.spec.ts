// Regression script for INS-005 (UI, through the screens): Read your volunteer numbers.
// Skeleton written by tools/generators/regression from the @card:INS-005 scenarios in
// score/acceptance/ins.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('INS-005 Read your volunteer numbers', () => {
    test.fixme(
        'A coordinator sees active volunteers for the last 12 months @card:INS-005',
        { tag: '@ui' },
        async () => {
            // Tags: @card:INS-005 @api @ui @op:Insights.answerQuestion @op:Insights.exportInsightsCsv @op:Insights.getInsights @op:Insights.listQuestions @op:Insights.rebuildSnapshots
            // Given the default Portwood Settings
            // And the Portwood Settings Small Group Size is 10
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And Metric Snapshots "Active People" with Period "Month" for each of the last 12 months, each with Value 20 or more
            // And "Casey Coordinator" is signed in to the Console
            // When "Casey Coordinator" opens the Console at "#/insights" and picks "Active People" for the last 12 months
            // Then the tile shows this month's "Active People" with last month's number beside it
            // And the trend chart has 12 points that match the Metric Snapshot values
            // And the chart has a text table of the same numbers for screen readers
        }
    );

    test.fixme('A ready-made question is answered with a number and a list @card:INS-005', { tag: '@ui' }, async () => {
        // Tags: @card:INS-005 @api @ui @op:Insights.answerQuestion @op:Insights.exportInsightsCsv @op:Insights.getInsights @op:Insights.listQuestions @op:Insights.rebuildSnapshots
        // Given the default Portwood Settings
        // And the Portwood Settings Small Group Size is 10
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And Metric Snapshots "New People" for each of the last 3 months with Values 12, 15, and 20
        // And "Casey Coordinator" is signed in to the Console
        // When "Casey Coordinator" opens the Console at "#/insights", opens Ask a question, and picks the question about new volunteers
        // Then the answer shows the number 47
        // And a list shows 12, 15, and 20 by month, with a link to the report behind it
    });

    test.fixme('The CSV matches the chart @card:INS-005', { tag: '@ui' }, async () => {
        // Tags: @card:INS-005 @api @ui @op:Insights.answerQuestion @op:Insights.exportInsightsCsv @op:Insights.getInsights @op:Insights.listQuestions @op:Insights.rebuildSnapshots
        // Given the default Portwood Settings
        // And the Portwood Settings Small Group Size is 10
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And Metric Snapshots "Hours" for each of the last 6 months
        // And "Casey Coordinator" is signed in to the Console
        // When "Casey Coordinator" opens the Console at "#/insights", picks "Hours" for the last 6 months, and clicks Download CSV
        // Then the downloaded CSV has one row per month with the same values the chart shows
        // And the CSV has no names
    });

    test.fixme('An admin rebuilds past days from the Insights page @card:INS-005', { tag: '@ui' }, async () => {
        // Tags: @card:INS-005 @api @ui @op:Insights.rebuildSnapshots
        // Given the default Portwood Settings
        // And the Portwood Settings Small Group Size is 10
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Andy Admin" with the "Portwood Admin" permission set group
        // And "Andy Admin" is signed in to the Console
        // When "Andy Admin" opens the Console at "#/insights", starts Rebuild past days, picks last week, and clicks the blue button on the review step
        // Then the page says 7 days will be rebuilt
        // And Insights.rebuildSnapshots was called with last week's range
        // And when "Casey Coordinator" opens "#/insights", Rebuild past days is not shown
    });

    test.fixme('The Insights page shows refusals in plain words @card:INS-005', { tag: '@ui' }, async () => {
        // Tags: @card:INS-005 @ui @op:Insights.answerQuestion @op:Insights.getInsights @op:Insights.rebuildSnapshots @negative
        // Given the default Portwood Settings
        // And the Portwood Settings Small Group Size is 10
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And these cases, each tried on its own:
        //   | operation         | labelKey                      | message                                                  |
        //   | getInsights       | PW_Error_Validation           | Something needs a fix. Check the answers marked in red.  |
        //   | getInsights       | PW_Error_Ins_Unknown_Metric   | We don't know that number. Pick one from the list.       |
        //   | rebuildSnapshots  | PW_Error_Ins_Range_Too_Long   | Pick a range of five years or less.                      |
        //   | answerQuestion    | PW_Error_Ins_Unknown_Question | We don't know that question. Pick one from the list.     |
        // And Insights.the case's operation is set to fail with the case's labelKey
        // When "Casey Coordinator" opens the Console at "#/insights" and runs the step that calls the case's operation
        // Then the step shows the case's message
    });

    test.fixme('The question list stays usable with 200 questions @card:INS-005', { tag: '@ui' }, async () => {
        // Tags: @card:INS-005 @ui @op:Insights.listQuestions @bulk @a11y
        // Given the default Portwood Settings
        // And the Portwood Settings Small Group Size is 10
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And Insights.listQuestions returns 200 QuestionItems
        // When "Casey Coordinator" opens Ask a question on "#/insights"
        // Then the list is paged, sorted, and every row is reachable by keyboard
    });

    test.fixme('The Insights page works by keyboard only @card:INS-005', { tag: '@ui' }, async () => {
        // Tags: @card:INS-005 @ui @op:Insights.answerQuestion @op:Insights.exportInsightsCsv @op:Insights.getInsights @op:Insights.listQuestions @op:Insights.rebuildSnapshots @a11y
        // Given the default Portwood Settings
        // And the Portwood Settings Small Group Size is 10
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // When "Casey Coordinator" opens the Console at "#/insights" and uses only the keyboard
        // Then every control is reachable with visible focus
        // And axe finds no WCAG 2.1 AA violations
    });
});
