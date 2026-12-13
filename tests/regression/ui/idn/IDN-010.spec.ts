// Regression script for IDN-010 (UI, through the screens): Find people for portal sign-ins by name.
// Skeleton written by tools/generators/regression from the @card:IDN-010 scenarios in
// score/acceptance/idn.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('IDN-010 Find people for portal sign-ins by name', () => {
    test.fixme('An admin finds a person by name to end their sessions @card:IDN-010', { tag: '@ui' }, async () => {
        // Tags: @card:IDN-010 @ui @op:People.listPeople @op:PortalIdentity.revokeSessions
        // Given an admin with the PW_Admin permission set group
        // And Active volunteers "Ana Ruiz" and "Ana Lopez", and Ana Ruiz is signed in on two devices
        // When the admin opens Portal access, types "Ana R", picks "Ana Ruiz", and clicks End sessions
        // Then both of Ana Ruiz's Portal Sessions are revoked and Ana Lopez's are not
        // And no Contact Id was typed or shown
    });
});
