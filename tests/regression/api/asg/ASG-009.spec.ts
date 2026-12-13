// Regression script for ASG-009 (API, through the Apex REST resources): See a person schedule in the Console.
// Skeleton written by tools/generators/regression from the @card:ASG-009 scenarios in
// score/acceptance/asg.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('ASG-009 See a person schedule in the Console', () => {
    test.fixme('The Console schedule page opens for one person @card:ASG-009', { tag: '@api' }, async () => {
        // Tags: @card:ASG-009 @api @ui @op:Assignment.listPersonSchedule @op:Hours.getHoursTotals
        // Given a volunteer "Ana Ruiz" with a Confirmed Assignment in 2 days and a Completed Assignment 5 days ago with Hours 3.00
        // And Ana has 12.00 Lifetime Hours
        // When a coordinator opens #/people/<Ana's Contact Id>/schedule in the Console
        // Then the page names Ana and shows 12 hours all time
        // And Upcoming lists the shift in 2 days, and Past lists the shift 5 days ago as attended with 3 hours
    });
});
