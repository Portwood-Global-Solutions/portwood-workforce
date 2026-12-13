// Regression script for HRS-006 (UI, through the screens): Log hours for someone.
// Skeleton written by tools/generators/regression from the @card:HRS-006 scenarios in
// score/acceptance/hrs.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('HRS-006 Log hours for someone', () => {
    test.fixme('A coordinator logs two hours for three people @card:HRS-006', { tag: '@ui' }, async () => {
        // Tags: @card:HRS-006 @api @ui @op:Hours.logHours
        // Given volunteers "Ana Ruiz", "Ben Cole", and "Dee Shah"
        // And a coordinator clicks Log hours on the Approve Hours screen
        // When the coordinator picks the three people, picks yesterday and 2 hours, checks the answers, and clicks Save
        // Then one logHours call with contactIds for the three people gives each of them a Time Entry for yesterday with Hours 2.00
        // And the wizard ends on a done step that names the three people
    });

    test.fixme('Hours in the future are refused @card:HRS-006', { tag: '@ui' }, async () => {
        // Tags: @card:HRS-006 @api @ui @op:Hours.logHours @negative
        // Given a volunteer "Ana Ruiz"
        // And a coordinator is on the date step of Log hours for Ana
        // When the coordinator picks tomorrow's date and 2 hours and clicks Save on the review step
        // Then the date step shows the message for "PW_Error_Validation" in plain words
        // And no Time Entry is created
    });

    test.fixme('The new hours show in the totals @card:HRS-006', { tag: '@ui' }, async () => {
        // Tags: @card:HRS-006 @api @ui @op:Hours.logHours @op:Hours.getHoursTotals
        // Given "Ana Ruiz" has 10.00 Lifetime Hours
        // And a coordinator logs 2 hours for Ana for yesterday in Log hours
        // When the wizard finishes
        // Then the done step shows Ana's totals from getHoursTotals with 12.00 lifetime hours
    });

    test.fixme(
        'Log hours reaches Save with the required answers and the blue button only @card:HRS-006',
        { tag: '@ui' },
        async () => {
            // Tags: @card:HRS-006 @ui @op:Hours.logHours @op:Hours.getHoursTotals
            // Given a volunteer "Ana Ruiz"
            // When a coordinator opens Log hours, gives only the required answers, and clicks only the blue button on each step
            // Then the wizard reaches Save, logs the hours, and calls getHoursTotals
        }
    );

    test.fixme('Stop saves a Log hours draft and reopening resumes it @card:HRS-006', { tag: '@ui' }, async () => {
        // Tags: @card:HRS-006 @ui @op:Setup.saveWizardDraft @op:Setup.listWizardDrafts
        // Given a coordinator is on the date step of Log hours with Ana picked
        // When the coordinator clicks the red Stop button
        // Then a draft is saved, and reopening Log hours resumes at the date step with Ana picked
        // And Back on each step is a plain link
    });

    test.fixme('Log hours works by keyboard alone @card:HRS-006', { tag: '@ui' }, async () => {
        // Tags: @card:HRS-006 @ui @a11y
        // Given a coordinator opens Log hours
        // When the coordinator completes every step using only the keyboard
        // Then every control is reachable with visible focus
        // And axe finds no WCAG 2.1 AA violations
    });
});
