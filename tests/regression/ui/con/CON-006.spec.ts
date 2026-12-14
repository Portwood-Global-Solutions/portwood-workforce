// Regression script for CON-006 (UI, through the screens): Wizard engine: an async onNext hook and a main button label per wizard.
// Skeleton written by tools/generators/regression from the @card:CON-006 scenarios in
// score/acceptance/con.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('CON-006 Wizard engine: an async onNext hook and a main button label per wizard', () => {
    test.fixme('A step can run work before the wizard moves on @card:CON-006', { tag: '@ui' }, async () => {
        // Tags: @card:CON-006 @ui
        // Given a wizard whose second step has an onNext hook that takes 2 seconds and returns a count
        // When the person presses the blue button on that step
        // Then the blue button shows it is working and ignores a second press, and Back and Stop wait
        // And the next step shows the count the hook returned
    });

    test.fixme('A step whose work fails stays put with its message @card:CON-006', { tag: '@ui' }, async () => {
        // Tags: @card:CON-006 @ui @negative
        // Given a wizard whose second step has an onNext hook that fails with "PW_Error_Mig_Trial_First"
        // When the person presses the blue button on that step
        // Then the step stays open with the message for "PW_Error_Mig_Trial_First" in plain words
        // And every answer is kept
    });

    test.fixme('A wizard can name its main button @card:CON-006', { tag: '@ui' }, async () => {
        // Tags: @card:CON-006 @ui
        // Given a wizard whose publishLabelKey names a label that says "Start"
        // When the person reaches the review step
        // Then the blue button says "Start"
        // And a wizard with no publishLabelKey still says "Publish"
    });
});
