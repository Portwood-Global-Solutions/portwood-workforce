// Regression script for ASG-009 (UI, through the screens): See a person schedule in the Console.
// Skeleton written by tools/generators/regression from the @card:ASG-009 scenarios in
// score/acceptance/asg.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('ASG-009 See a person schedule in the Console', () => {
    test.fixme('The Console schedule page opens for one person @card:ASG-009', { tag: '@ui' }, async () => {
        // Tags: @card:ASG-009 @api @ui @op:Assignment.listPersonSchedule @op:Hours.getHoursTotals
        // Given a volunteer "Ana Ruiz" with a Confirmed Assignment in 2 days and a Completed Assignment 5 days ago with Hours 3.00
        // And Ana has 12.00 Lifetime Hours
        // When a coordinator opens #/people/<Ana's Contact Id>/schedule in the Console
        // Then the page names Ana and shows 12 hours all time
        // And Upcoming lists the shift in 2 days, and Past lists the shift 5 days ago as attended with 3 hours
    });

    test.fixme('The Console schedule page for an unknown person says so @card:ASG-009', { tag: '@ui' }, async () => {
        // Tags: @card:ASG-009 @ui @op:Assignment.listPersonSchedule @negative
        // Given a coordinator in the Console
        // When the coordinator opens #/people/<an Id that is not a Contact>/schedule
        // Then the page shows the message for "PW_Error_Not_Found" in plain words
        // And a link back to Home
    });

    test.fixme('The Console schedule page works by keyboard alone @card:ASG-009', { tag: '@ui' }, async () => {
        // Tags: @card:ASG-009 @ui @a11y
        // Given a coordinator has Ana's schedule page open in the Console
        // When the coordinator moves between Upcoming and Past using only the keyboard
        // Then every control is reachable with visible focus
        // And axe finds no WCAG 2.1 AA violations
    });
});
