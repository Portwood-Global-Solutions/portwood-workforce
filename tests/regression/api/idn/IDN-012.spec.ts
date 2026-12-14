// Regression script for IDN-012 (API, through the Apex REST resources): Portal identity: welcome links work as the Automated Process user.
// Skeleton written by tools/generators/regression from the @card:IDN-012 scenarios in
// score/acceptance/idn.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('IDN-012 Portal identity: welcome links work as the Automated Process user', () => {
    test.fixme(
        'Welcome links work when the system approves an application @card:IDN-012',
        { tag: '@api' },
        async () => {
            // Tags: @card:IDN-012 @api @op:PortalIdentity.issueWelcomeLinks @system
            // Given Contacts "Ana Ruiz" (Active, with an email) and "Ben Ortiz" (Active, with no email)
            // When the system calls PortalIdentity.issueWelcomeLinks for both, running as a user with no Portwood permission set
            // Then the answer has one welcome link, for "Ana Ruiz", that signs her in once within Welcome Link Days
            // And "Ben Ortiz" gets no link
        }
    );
});
