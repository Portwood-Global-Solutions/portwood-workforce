// Regression script for IDN-009 (API, through the Apex REST resources): Sign-in codes are 8 digits.
// Skeleton written by tools/generators/regression from the @card:IDN-009 scenarios in
// score/acceptance/idn.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('IDN-009 Sign-in codes are 8 digits', () => {
    test.fixme('A code that is not 8 digits is refused like a wrong code @card:IDN-009', { tag: '@api' }, async () => {
        // Tags: @card:IDN-009 @api @op:PortalIdentity.exchangeCode @guest @public @negative @security
        // Given Ana asked for a sign-in email and has a live 8-digit code
        // And no session
        // When someone trades Ana's email with a 6-digit code, a 9-digit code, and a code with a letter in it
        // Then each answer is "PW_Error_Idn_Code_Wrong" with the same status and body a wrong 8-digit code gets
        // And each counts as one wrong try on Ana's code
    });

    test.fixme('With the default limits a code cannot be guessed in a day @card:IDN-009', { tag: '@api' }, async () => {
        // Tags: @card:IDN-009 @api @op:PortalIdentity.exchangeCode @guest @public @security
        // Given the default Portwood Settings: Max Wrong Tries 5, Requests per Hour 10, and Org Wrong Tries 50
        // When the red team counts the most codes one address can be sent in a day and the wrong tries each allows
        // Then one address allows at most 1,200 counted guesses a day, against 100,000,000 possible codes
        // And the chance of a right guess in a day is at most 1 in 83,333 (it was 1 in 833 with 6 digits)
        // And the RT-17 case, a guess compared just as the org limit fills, is counted and refused
    });
});
