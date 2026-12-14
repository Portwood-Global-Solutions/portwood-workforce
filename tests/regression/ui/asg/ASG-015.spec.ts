// Regression script for ASG-015 (UI, through the screens): Open one shift from a link.
// Skeleton written by tools/generators/regression from the @card:ASG-015 scenarios in
// score/acceptance/asg.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('ASG-015 Open one shift from a link', () => {
    test.fixme('A link to one shift opens its details on the sign-up page @card:ASG-015', { tag: '@ui' }, async () => {
        // Tags: @card:ASG-015 @ui
        // Given an open public Shift "Monday Sort" on 2027-03-01 with 3 spots left
        // And 20 other open public Shifts that day
        // When anyone opens the portal at "#/shifts?shift=<Id of Monday Sort>&on=2027-03-01"
        // Then the details of "Monday Sort" are open and in view, and its Sign up button has focus
    });

    test.fixme('A link to a shift that is no longer open says so @card:ASG-015', { tag: '@ui' }, async () => {
        // Tags: @card:ASG-015 @ui @negative
        // Given a Shift "Monday Sort" on 2027-03-01 that is full
        // And 2 other open public Shifts that day
        // When anyone opens the portal at "#/shifts?shift=<Id of Monday Sort>&on=2027-03-01"
        // Then a note says in plain words that this shift is no longer open
        // And the 2 other shifts that day are listed
    });
});
