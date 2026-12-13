// Regression script for SCR-005 (API, through the Apex REST resources): Finish your screening steps.
// Skeleton written by tools/generators/regression from the @card:SCR-005 scenarios in
// score/acceptance/scr.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('SCR-005 Finish your screening steps', () => {
    test.fixme('A volunteer sees two steps left @card:SCR-005', { tag: '@api' }, async () => {
        // Tags: @card:SCR-005 @api @ui @op:Screening.listMyScreeningSteps @guest
        // Given a plan "Mentor Screening" with steps "Interview", "Two references", and "Background check"
        // And a volunteer "Ana Ruiz" who passed "Interview" and has the other two Not Started
        // And Ana is signed in to the portal
        // When Ana clicks Screening
        //   """
        //   {{site}}/#/screening
        //   """
        // Then she sees "2 steps left"
        // And she sees "Two references" and "Background check", each with what to do next
    });

    test.fixme('A finished step shows as done @card:SCR-005', { tag: '@api' }, async () => {
        // Tags: @card:SCR-005 @api @ui @op:Screening.listMyScreeningSteps @guest
        // Given a volunteer "Ana Ruiz" who passed "Interview" and was waived on "Orientation"
        // And Ana is signed in to the portal
        // When Ana clicks Screening
        // Then "Interview" and "Orientation" show as done, with a check mark and the word Done
    });

    test.fixme('A person with no plan sees nothing to do @card:SCR-005', { tag: '@api' }, async () => {
        // Tags: @card:SCR-005 @api @ui @op:Screening.listMyScreeningSteps @guest
        // Given a volunteer "Dev Shah" who is not on any screening plan
        // And Dev is signed in to the portal
        // When Dev clicks Screening
        // Then he sees that he has no screening steps to do
        // And listMyScreeningSteps answered an empty list
    });
});
