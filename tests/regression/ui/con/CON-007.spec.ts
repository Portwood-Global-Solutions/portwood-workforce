// Regression script for CON-007 (UI, through the screens): Console menu: hide the parts that are turned off.
// Skeleton written by tools/generators/regression from the @card:CON-007 scenarios in
// score/acceptance/con.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('CON-007 Console menu: hide the parts that are turned off', () => {
    test.fixme('The Console menu hides parts that are turned off @card:CON-007', { tag: '@ui' }, async () => {
        // Tags: @card:CON-007 @ui
        // Given Portwood Settings with Kiosk On unchecked
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group, signed in to the Console
        // When "Casey Coordinator" opens the Console
        // Then the menu has no Kiosk entry
        // And opening "#/kiosk" still shows that page
    });
});
