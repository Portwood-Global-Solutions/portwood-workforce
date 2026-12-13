// Regression script for CON-002 (UI, through the screens): Pick up a wizard where you stopped.
// Skeleton written by tools/generators/regression from the @card:CON-002 scenarios in
// score/acceptance/con.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('CON-002 Pick up a wizard where you stopped', () => {
    test.fixme('Stop saves a wizard draft in the org @card:CON-002', { tag: '@ui' }, async () => {
        // Tags: @card:CON-002 @ui @op:Setup.saveWizardDraft @op:Setup.listWizardDrafts
        // Given a coordinator with the PW_Coordinator permission set group
        // And the coordinator has answered the first two steps of a Console wizard (the script uses the demo "New shift schedule" wizard, which is always deployed)
        // When the coordinator presses the red Stop button on step 3
        // Then a Wizard Draft record holds the wizard, the step, and the answers
        // And Home lists the draft with its title and "step 3"
        // And opening the draft from another browser lands on step 3 with the answers kept
    });

    test.fixme('A draft leaves Home once its wizard is published @card:CON-002', { tag: '@ui' }, async () => {
        // Tags: @card:CON-002 @ui @op:Setup.discardWizardDraft
        // Given a coordinator with a saved draft listed on Home
        // When the coordinator opens the draft and presses the blue button through to Publish
        // Then the wizard throws the draft away through Setup.discardWizardDraft
        // And the Wizard Draft record is gone
        // And Home no longer lists the draft
    });
});
