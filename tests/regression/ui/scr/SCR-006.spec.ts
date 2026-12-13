// Regression script for SCR-006 (UI, through the screens): Give a reference.
// Skeleton written by tools/generators/regression from the @card:SCR-006 scenarios in
// score/acceptance/scr.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('SCR-006 Give a reference', () => {
    test.fixme('A referee fills in the form once @card:SCR-006', { tag: '@ui' }, async () => {
        // Tags: @card:SCR-006 @api @ui @op:Screening.getReferenceForm @op:Screening.submitReference @public
        // Given a volunteer "Ana Ruiz" with a Reference requested from "Pat Lane", its link unused and not expired
        // And nobody is signed in to the portal
        // When Pat opens the link from the email, answers every question, and clicks Send
        //   """
        //   {{site}}/#/reference with the key after "#"; the page removes the key from the address bar
        //   """
        // Then Pat sees a thank-you message
        // And the Reference has Status "Received" with Pat's answers
        // And no request the page sent carried a session field
    });

    test.fixme('A used link cannot be used again @card:SCR-006', { tag: '@ui' }, async () => {
        // Tags: @card:SCR-006 @api @ui @op:Screening.getReferenceForm @public @negative
        // Given a Reference from "Pat Lane" whose answers were already sent
        // When Pat opens the same link again
        // Then the page shows the message for "PW_Error_Scr_Link_Used"
        // And no form is shown
    });

    test.fixme('An expired link says to ask for a new one @card:SCR-006', { tag: '@ui' }, async () => {
        // Tags: @card:SCR-006 @api @ui @op:Screening.getReferenceForm @public @negative
        // Given a Reference from "Pat Lane" whose Link Expires At was yesterday
        // When Pat opens the link
        // Then the page shows the message for "PW_Error_Scr_Link_Used" and tells Pat to ask the organization for a new link
        // And no form is shown
    });

    test.fixme(
        'A reference with a required answer missing says what to fix @card:SCR-006',
        { tag: '@ui' },
        async () => {
            // Tags: @card:SCR-006 @api @ui @op:Screening.submitReference @public @negative
            // Given a Reference from "Pat Lane", its link unused and not expired
            // When Pat opens the link, leaves a required question blank, and clicks Send
            // Then the page shows the message for "PW_Error_Validation" next to the question
            // And the Reference still has Status "Requested"
        }
    );

    test.fixme('Too many tries on the reference form says to wait @card:SCR-006', { tag: '@ui' }, async () => {
        // Tags: @card:SCR-006 @api @ui @op:Screening.getReferenceForm @public @negative @security
        // Given the reference form's rate limit for Pat's address is reached
        // When Pat opens the link
        // Then the page shows the message for "PW_Error_Rate_Limited"
    });

    test.fixme(
        'The reference form works on a phone, zoomed in, and with the keyboard alone @card:SCR-006',
        { tag: '@ui' },
        async () => {
            // Tags: @card:SCR-006 @ui @public @a11y
            // Given a Reference from "Pat Lane", its link unused and not expired
            // When Pat opens the form at 320 pixels wide, and again with the browser zoomed to 200%
            // Then nothing is cut off and nothing scrolls sideways
            // And every control is reachable with Tab and shows a visible focus ring
            // And axe finds no WCAG 2.1 AA violations
        }
    );
});
