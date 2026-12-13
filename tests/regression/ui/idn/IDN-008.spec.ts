// Regression script for IDN-008 (UI, through the screens): Portal email change: approve at the current address, verify the new one.
// Skeleton written by tools/generators/regression from the @card:IDN-008 scenarios in
// score/acceptance/idn.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('IDN-008 Portal email change: approve at the current address, verify the new one', () => {
    test.fixme('My profile and the confirm page say which inbox to check @card:IDN-008', { tag: '@ui' }, async () => {
        // Tags: @card:IDN-008 @ui @op:PortalIdentity.saveMyProfile @op:PortalIdentity.confirmEmailChange @guest
        // Given Ana is signed in to the portal
        // When Ana changes her email on My profile and clicks Save
        // Then My profile says to check "ana.ruiz@example.org" to approve the change, and still shows that address as her email
        // When Ana opens the approve link from that email
        // Then the confirm page posts the key in the request body, removes it from the address bar, and says to check the new address
        // When Ana opens the verify link from the new address
        // Then the confirm page says the email changed and sends her to Sign in
    });
});
