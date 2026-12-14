// Regression script for IDN-014 (API, through the Apex REST resources): Sign-in picks the Contact that had the email first.
// Skeleton written by tools/generators/regression from the @card:IDN-014 scenarios in
// score/acceptance/idn.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('IDN-014 Sign-in picks the Contact that had the email first', () => {
    test.fixme(
        'Two Contacts with one email: the link signs in to the one made first @card:IDN-014',
        { tag: '@api' },
        async () => {
            // Tags: @card:IDN-014 @api @op:PortalIdentity.requestSignIn @op:PortalIdentity.exchangeLink @public @security
            // Given a volunteer "Ana Ruiz" with email "ana.ruiz@example.org"
            // And a second Contact "Ana R" with email "ANA.RUIZ@example.org", made later and changed after Ana's
            // When Ana asks for a sign-in link for "ana.ruiz@example.org" and trades it for a session
            // Then the session is for Ana's first Contact
            // And the answer to the sign-in request is the same as for any other email
        }
    );
});
