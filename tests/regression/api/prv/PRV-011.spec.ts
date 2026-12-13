// Regression script for PRV-011 (API, through the Apex REST resources): Provider slots service: gift intake needs the intake permission.
// Skeleton written by tools/generators/regression from the @card:PRV-011 scenarios in
// score/acceptance/prv.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PRV-011 Provider slots service: gift intake needs the intake permission', () => {
    test.fixme('A gift needs the provider intake permission @card:PRV-011', { tag: '@api' }, async () => {
        // Tags: @card:PRV-011 @api @op:ProviderSlots.recordGifts @negative @security
        // Given neither NPSP nor Nonprofit Cloud is installed, and the donation slot is set up
        // When a user without PW_Provider_Intake records a gift of 20.00 for "Ava Reed"
        // Then the result fails with "PW_Error_Not_Authorized" and no Gift is saved
        // And the same gift from a user who holds PW_Provider_Intake is saved
    });
});
