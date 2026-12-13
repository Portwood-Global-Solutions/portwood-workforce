// Regression script for IDN-011 (API, through the Apex REST resources): One set of words for the sign-in email.
// Skeleton written by tools/generators/regression from the @card:IDN-011 scenarios in
// score/acceptance/idn.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('IDN-011 One set of words for the sign-in email', () => {
    test.fixme('The sign-in email has one set of words @card:IDN-011', { tag: '@api' }, async () => {
        // Tags: @card:IDN-011 @api @op:PortalIdentity.requestSignIn @public
        // Given "Ana Ruiz" has a portal sign-in email address
        // When anyone asks to sign in as Ana
        // Then PW_MagicLinkEmailJob sends one email whose subject is PW_Email_Magic_Link_Subject and whose body is PW_Email_Magic_Link_Body with her code and link
        // And the org has no custom label PW_Email_Login_Link_Subject or PW_Email_Login_Link_Body, and no template PW_Login_Link
    });
});
