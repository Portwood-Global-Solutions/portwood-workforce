// Regression script for IDN-005 (API, through the Apex REST resources): Update your profile.
// Skeleton written by tools/generators/regression from the @card:IDN-005 scenarios in
// score/acceptance/idn.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('IDN-005 Update your profile', () => {
    test.fixme('A volunteer changes their phone number @card:IDN-005', { tag: '@api' }, async () => {
        // Tags: @card:IDN-005 @api @ui @op:PortalIdentity.getMyProfile @op:PortalIdentity.saveMyProfile @guest
        // Given Ana is signed in to the portal with Phone "555-0100"
        // When Ana opens My profile, changes her phone to "555-0199", and clicks Save
        // Then the page says her profile is saved and shows "555-0199"
        // And Ana's Contact has Phone "555-0199"
    });

    test.fixme('A volunteer signs out a lost phone @card:IDN-005', { tag: '@api' }, async () => {
        // Tags: @card:IDN-005 @api @ui @op:PortalIdentity.listMySessions @op:PortalIdentity.revokeMySession @guest
        // Given Ana is signed in on "Ana's laptop" and also has a live session on "Ana's phone"
        // When Ana opens My profile, finds "Ana's phone" under her devices, and clicks Sign out
        // Then "Ana's phone" is gone from the list and "Ana's laptop" shows as this device
        // And the "Ana's phone" Portal Session has Revoked true
    });

    test.fixme('A friend referral sends one invite @card:IDN-005', { tag: '@api' }, async () => {
        // Tags: @card:IDN-005 @api @ui @op:PortalIdentity.referFriend @guest
        // Given Ana is signed in to the portal
        // When Ana opens Refer a friend, enters "Dev Shah" and "dev.shah@example.org", and clicks Send
        // Then the page thanks Ana
        // And exactly one invitation email is queued to "dev.shah@example.org"
    });
});
