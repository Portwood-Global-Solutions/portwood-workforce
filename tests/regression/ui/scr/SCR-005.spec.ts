// Regression script for SCR-005 (UI, through the screens): Finish your screening steps.
// Skeleton written by tools/generators/regression from the @card:SCR-005 scenarios in
// score/acceptance/scr.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('SCR-005 Finish your screening steps', () => {
    test.fixme('A volunteer sees two steps left @card:SCR-005', { tag: '@ui' }, async () => {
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

    test.fixme('A finished step shows as done @card:SCR-005', { tag: '@ui' }, async () => {
        // Tags: @card:SCR-005 @api @ui @op:Screening.listMyScreeningSteps @guest
        // Given a volunteer "Ana Ruiz" who passed "Interview" and was waived on "Orientation"
        // And Ana is signed in to the portal
        // When Ana clicks Screening
        // Then "Interview" and "Orientation" show as done, with a check mark and the word Done
    });

    test.fixme('A person with no plan sees nothing to do @card:SCR-005', { tag: '@ui' }, async () => {
        // Tags: @card:SCR-005 @api @ui @op:Screening.listMyScreeningSteps @guest
        // Given a volunteer "Dev Shah" who is not on any screening plan
        // And Dev is signed in to the portal
        // When Dev clicks Screening
        // Then he sees that he has no screening steps to do
        // And listMyScreeningSteps answered an empty list
    });

    test.fixme('Screening sends a signed-out visitor to Sign in @card:SCR-005', { tag: '@ui' }, async () => {
        // Tags: @card:SCR-005 @ui @guest @security
        // Given nobody is signed in to the portal
        // When a visitor opens Screening
        // Then the portal shows Sign in
        // And no signed-in operation is called
    });

    test.fixme('An expired session on Screening goes back to Sign in @card:SCR-005', { tag: '@ui' }, async () => {
        // Tags: @card:SCR-005 @ui @op:Screening.listMyScreeningSteps @guest @negative @security
        // Given Ana is signed in to the portal
        // And Ana's session expires while Screening is open
        // When Ana reloads Screening
        // Then listMyScreeningSteps answers status 401
        // And the portal clears the stored session and shows Sign in
        // And the session key never appears in the page address, in the browser history, or in a log line
    });

    test.fixme('A long list of screening steps stays usable @card:SCR-005', { tag: '@ui' }, async () => {
        // Tags: @card:SCR-005 @ui @op:Screening.listMyScreeningSteps @guest @bulk
        // Given a volunteer "Ana Ruiz" on plans with 200 screening steps in all
        // And Ana is signed in to the portal
        // When Ana clicks Screening
        // Then the list shows the steps a page at a time, steps to do first
        // And Ana can reach every page and every step with the keyboard alone
    });

    test.fixme(
        'Screening works on a phone, zoomed in, and with the keyboard alone @card:SCR-005',
        { tag: '@ui' },
        async () => {
            // Tags: @card:SCR-005 @ui @guest @a11y
            // Given Ana is signed in to the portal
            // When Ana opens Screening at 320 pixels wide, and again with the browser zoomed to 200%
            // Then nothing is cut off and nothing scrolls sideways
            // And every control is reachable with Tab and shows a visible focus ring
            // And axe finds no WCAG 2.1 AA violations
        }
    );
});
