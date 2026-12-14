// Regression script for SET-014 (UI, through the screens): Turn on sending to providers in Set up Portwood.
// Skeleton written by tools/generators/regression from the @card:SET-014 scenarios in
// score/acceptance/set.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('SET-014 Turn on sending to providers in Set up Portwood', () => {
    test.fixme(
        'The provider requests step sends the admin to Change Data Capture @card:SET-014',
        { tag: '@ui' },
        async () => {
            // Tags: @card:SET-014 @ui @op:Setup.verifySetupStep
            // Given an admin signed in to the Console
            // When the admin opens Set up Portwood and goes to the Provider requests step
            // Then the step explains in plain words why Portwood needs Change Data Capture on Outgoing Provider Request, and how to free a slot
            // And its Open Change Data Capture link goes to "/lightning/setup/CdcObjectEnablement/home"
            // And clicking Check shows what verifySetupStep found, in words
        }
    );
});
