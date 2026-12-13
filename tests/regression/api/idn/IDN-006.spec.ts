// Regression script for IDN-006 (API, through the Apex REST resources): Portal identity service: large org mode login.
// Skeleton written by tools/generators/regression from the @card:IDN-006 scenarios in
// score/acceptance/idn.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('IDN-006 Portal identity service: large org mode login', () => {
    test.fixme(
        'A large org mode volunteer signs in with a username and password @card:IDN-006',
        { tag: '@api' },
        async () => {
            // Tags: @card:IDN-006 @api @op:PortalIdentity.loginLargeOrg @guest @security
            // Given Portwood Settings Sign-In Mode is "Large"
            // And a volunteer "Ana Ruiz" with an Experience Cloud user, a site member through PW_Portal_Member
            // When Ana's browser posts the plain HTML sign-in form, username and password in the POST body, to the login resource
            // Then the answer is HTTP 303 See Other with Location set to the site's frontdoor address
            // And the answer body holds no address, session, or token
            // And the answer has Cache-Control "no-store"
        }
    );

    test.fixme('Every failed password sign-in gets the same answer @card:IDN-006', { tag: '@api' }, async () => {
        // Tags: @card:IDN-006 @api @op:PortalIdentity.loginLargeOrg @guest @security
        // Given Portwood Settings Sign-In Mode is "Large"
        // And a volunteer "Ana Ruiz" with an Experience Cloud user
        // When a visitor posts Ana's username with a wrong password, then an unknown username, then a deactivated user's username
        // Then all three answers are the same HTTP status, body, and headers, with Cache-Control "no-store"
        // And no log line, Error Log, or Rate Limit Bucket holds a username or a password, only the username's digest
    });

    test.fixme(
        'Too many tries for one username answers 429 before Site.login @card:IDN-006',
        { tag: '@api' },
        async () => {
            // Tags: @card:IDN-006 @api @op:PortalIdentity.loginLargeOrg @guest @security
            // Given Portwood Settings Sign-In Mode is "Large"
            // And a volunteer "Ana Ruiz" with an Experience Cloud user
            // When a visitor posts Ana's username with a wrong password 6 times in 15 minutes
            // Then the 6th answer is HTTP 429 with labelKey "PW_Error_Rate_Limited", and Site.login was not called for it
            // And after 20 tries in one day, Ana's username answers 429 for the rest of the day, even with the right password
        }
    );

    test.fixme(
        'Too many tries from one network answers 429, and X-Forwarded-For changes nothing @card:IDN-006',
        { tag: '@api' },
        async () => {
            // Tags: @card:IDN-006 @api @op:PortalIdentity.loginLargeOrg @guest @security
            // Given Portwood Settings Sign-In Mode is "Large"
            // When one network posts 31 sign-ins in 15 minutes, each for a different username, with a different X-Forwarded-For header each time
            // Then the 31st answer is HTTP 429 with labelKey "PW_Error_Rate_Limited"
            // And the count is kept per network (an IPv6 address counts by its /64), taken from the connection, never from X-Forwarded-For
        }
    );

    test.fixme(
        'The password sign-in takes its answers only from the POST body @card:IDN-006',
        { tag: '@api' },
        async () => {
            // Tags: @card:IDN-006 @api @op:PortalIdentity.loginLargeOrg @guest @negative
            // Given Portwood Settings Sign-In Mode is "Large"
            // When a visitor sends the username and password in the query string, or a username over 80 characters, or a password over 128
            // Then the answer is HTTP 400 with labelKey "PW_Error_Validation"
            // And Site.login is not called
        }
    );

    test.fixme('Small org mode refuses the password sign-in @card:IDN-006', { tag: '@api' }, async () => {
        // Tags: @card:IDN-006 @api @op:PortalIdentity.loginLargeOrg @guest @negative
        // Given Portwood Settings Sign-In Mode is "Small"
        // When a visitor posts a username and password to the login resource
        // Then the answer is HTTP 400 with labelKey "PW_Error_Feature_Off" and Cache-Control "no-store"
        // And Site.login is not called
    });
});
