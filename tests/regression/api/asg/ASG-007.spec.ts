// Regression script for ASG-007 (API, through the Apex REST resources): See a person schedule on their record.
// Skeleton written by tools/generators/regression from the @card:ASG-007 scenarios in
// score/acceptance/asg.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('ASG-007 See a person schedule on their record', () => {
    test.fixme('Upcoming shifts show first @card:ASG-007', { tag: '@api' }, async () => {
        // Tags: @card:ASG-007 @api @ui @op:Assignment.listPersonSchedule
        // Given a volunteer "Ana Ruiz" with a Confirmed Assignment in 2 days, one in 9 days, and a Completed Assignment 5 days ago
        // When a coordinator opens Ana's Contact record page
        // Then the schedule card lists the shift in 2 days first, then the one in 9 days
        // And the past shift is listed after them under Past
    });

    test.fixme('Past shifts show attended or no-show @card:ASG-007', { tag: '@api' }, async () => {
        // Tags: @card:ASG-007 @api @ui @op:Assignment.listPersonSchedule
        // Given a volunteer "Ana Ruiz" with a Completed Assignment 5 days ago with Hours 3.00 and a No Show Assignment 12 days ago
        // When a coordinator opens Ana's Contact record page
        // Then the schedule card shows the shift 5 days ago as attended with 3 hours
        // And the shift 12 days ago as a no-show, in words and with an icon, not color alone
    });

    test.fixme('A person with no shifts says so @card:ASG-007', { tag: '@api' }, async () => {
        // Tags: @card:ASG-007 @api @ui @op:Assignment.listPersonSchedule
        // Given a volunteer "Ben Cole" with no Assignments
        // When a coordinator opens Ben's Contact record page
        // Then the schedule card says Ben has no shifts yet, in plain words
    });
});
