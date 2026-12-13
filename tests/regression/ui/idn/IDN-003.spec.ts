// Regression script for IDN-003 (UI, through the screens): Manage portal sign-ins.
// Skeleton written by tools/generators/regression from the @card:IDN-003 scenarios in
// score/acceptance/idn.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('IDN-003 Manage portal sign-ins', () => {
    test.fixme('An admin ends every session for one person @card:IDN-003', { tag: '@ui' }, async () => {
        // Tags: @card:IDN-003 @api @ui @op:PortalIdentity.revokeSessions
        // Given an admin
        // And Ana has live sessions on "Ana's phone" and "Ana's laptop"
        // When the admin opens Portal access, finds "Ana Ruiz", and clicks End sessions
        // Then the screen says 2 sessions were ended
        // And both of Ana's Portal Sessions have Revoked true
    });

    test.fixme('Portal users are created only in large org mode @card:IDN-003', { tag: '@ui' }, async () => {
        // Tags: @card:IDN-003 @card:IDN-002 @api @ui @op:PortalIdentity.createPortalUsers @negative
        // Given an admin
        // And Portwood Settings has Sign-In Mode "Small"
        // And an Active volunteer "Ana Ruiz" with an email
        // When the admin asks to make a portal user for Ana
        // Then the call is refused with "PW_Error_Feature_Off"
        // And the Portal access screen shows no Create portal users button, and the message for "PW_Error_Feature_Off" when the call is made anyway
        // And no User is created
    });

    test.fixme('A person without an email cannot get a portal user @card:IDN-003', { tag: '@ui' }, async () => {
        // Tags: @card:IDN-003 @api @ui @op:PortalIdentity.createPortalUsers @negative
        // Given an admin
        // And Portwood Settings has Sign-In Mode "Large"
        // And an Active volunteer "Ana Ruiz" with an email and an Active volunteer "Sam Lee" with no email
        // When the admin makes portal users for Ana and Sam
        // Then Ana's result has success true and Sam's result has success false with errorKey "PW_Error_Validation"
        // And the screen lists Sam with the message for "PW_Error_Validation" in plain words
        // And only Ana has a User
    });

    test.fixme('The Portal access screen works with the keyboard alone @card:IDN-003', { tag: '@ui' }, async () => {
        // Tags: @card:IDN-003 @ui @op:PortalIdentity.revokeSessions @op:PortalIdentity.createPortalUsers @a11y
        // Given an admin
        // And 200 volunteers in the fixtures
        // When the admin uses Portal access with only the keyboard
        // Then every control is reachable with visible focus and the list of 200 rows is paged and sorted
        // And axe finds no WCAG 2.1 AA violations
        // And when the mock transport answers revokeSessions with "PW_Error_Too_Many", its message shows in plain words on the step
    });
});
