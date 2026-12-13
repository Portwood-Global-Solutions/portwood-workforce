// Regression script for HRS-012 (UI, through the screens): Report on volunteer hours.
// Skeleton written by tools/generators/regression from the @card:HRS-012 scenarios in
// score/acceptance/hrs.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('HRS-012 Report on volunteer hours', () => {
    test.fixme('Hours by program this year match the Console totals @card:HRS-012', { tag: '@ui' }, async () => {
        // Tags: @card:HRS-012 @api @ui
        // Given the Program "Food Pantry" has 30.00 approved hours this year from Assignments and 6.00 from Time Entries
        // And the Program "Youth Mentoring" has 12.00 approved hours this year
        // And a coordinator with the PW_Coordinator permission set group
        // When the coordinator opens the PW_Hours_By_Program report (Hours by Program) in the Portwood Hours folder
        // Then the report shows Food Pantry 36.00 and Youth Mentoring 12.00 for this year
        // And those numbers match the hours the Console shows for each program
    });

    test.fixme('No-show rate by program shows @card:HRS-012', { tag: '@ui' }, async () => {
        // Tags: @card:HRS-012 @api @ui
        // Given the Program "Food Pantry" has 18 Completed and 2 No Show Assignments this year
        // And a coordinator with the PW_Coordinator permission set group
        // When the coordinator opens the PW_No_Show_Rate_By_Program report in the Portwood Hours folder
        // Then Food Pantry shows a no-show rate of 10%
    });

    test.fixme('The dashboard refreshes with new hours @card:HRS-012', { tag: '@ui' }, async () => {
        // Tags: @card:HRS-012 @api @ui
        // Given the Portwood Hours dashboard (PW_Hours_Dashboard) shows Food Pantry with 36.00 hours this year
        // And a coordinator approves a new 4.00-hour Time Entry in Food Pantry
        // When the coordinator opens the Portwood Hours dashboard and clicks Refresh
        // Then Food Pantry shows 40.00 hours this year
        // And each dashboard chart shows the same numbers as its source report
    });
});
