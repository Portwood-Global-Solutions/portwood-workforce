// Regression script for WVR-005 (UI, through the screens): Sign a waiver.
// Skeleton written by tools/generators/regression from the @card:WVR-005 scenarios in
// score/acceptance/wvr.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('WVR-005 Sign a waiver', () => {
    test.fixme('A volunteer signs a waiver by typing their name @card:WVR-005', { tag: '@ui' }, async () => {
        // Tags: @card:WVR-005 @api @ui @op:Waiver.listWaiversToSign @op:Waiver.signWaiver @guest
        // Given an Active "Warehouse Waiver" that Ana Ruiz must sign for her Saturday shift
        // And Ana is signed in to the portal
        // And Ana has Waivers open
        //   """
        //   {{site}}/#/waivers
        //   """
        // When Ana opens "Warehouse Waiver", reads to the end, checks that she agrees to sign online, types "Ana Ruiz", draws her mark, and taps Sign
        // Then the page says the waiver is signed, with a link to the signed PDF
        // And "Warehouse Waiver" leaves her Waivers to sign list
        // And Ana has a Valid Waiver Signature with Signed Name "Ana Ruiz" and Channel "Portal"
    });

    test.fixme('A minor waiver asks for a parent @card:WVR-005', { tag: '@ui' }, async () => {
        // Tags: @card:WVR-005 @api @ui @op:Waiver.listWaiversToSign @op:Waiver.signWaiver @guest
        // Given an Active "Warehouse Waiver" with Guardian Signs for Minors true
        // And Mia Cole, age 15, whose Guardian is Ben Cole, must sign it
        // And Ben is signed in to the portal
        // When Ben opens Waivers
        // Then he sees "Warehouse Waiver" for Mia, marked as needing a parent or guardian to sign
        // And signing it asks for the parent's own name, not Mia's
    });

    test.fixme(
        'A minor who opens a guardian waiver is told a parent must sign @card:WVR-005',
        { tag: '@ui' },
        async () => {
            // Tags: @card:WVR-005 @api @ui @op:Waiver.signWaiver @guest @negative
            // Given an Active "Warehouse Waiver" with Guardian Signs for Minors true
            // And Mia Cole, age 15, is signed in to the portal
            // When Mia opens "Warehouse Waiver" and taps Sign
            // Then the step shows the message for "PW_Error_Wvr_Guardian_Required"
            // And Mia has no Waiver Signature
        }
    );

    test.fixme('A signed waiver shows with its date @card:WVR-005', { tag: '@ui' }, async () => {
        // Tags: @card:WVR-005 @api @ui @op:Waiver.listMySignedWaivers @guest
        // Given Ana Ruiz signed "Warehouse Waiver" version 2 on the 3rd of last month
        // And Ana is signed in to the portal
        // When Ana opens Waivers and clicks Signed
        // Then she sees "Warehouse Waiver" with the date she signed it and when it expires
        // And a Download link opens the signed PDF
    });

    test.fixme('Signing without the consent box says what to fix @card:WVR-005', { tag: '@ui' }, async () => {
        // Tags: @card:WVR-005 @api @ui @op:Waiver.signWaiver @guest @negative
        // Given Ana Ruiz is signed in to the portal with "Warehouse Waiver" to sign
        // When Ana reads to the end, types her name, leaves the agree box empty, and taps Sign
        // Then the step shows the message for "PW_Error_Wvr_Consent_Missing"
        // And Ana has no Waiver Signature
    });

    test.fixme('Signing before reading to the end says what to fix @card:WVR-005', { tag: '@ui' }, async () => {
        // Tags: @card:WVR-005 @api @ui @op:Waiver.signWaiver @guest @negative
        // Given Ana Ruiz is signed in to the portal with "Warehouse Waiver" to sign
        // When Ana taps Sign without scrolling to the end of the text
        // Then the step shows the message for "PW_Error_Wvr_Not_Scrolled"
        // And Ana has no Waiver Signature
    });

    test.fixme('A waiver that changed while reading shows the new text @card:WVR-005', { tag: '@ui' }, async () => {
        // Tags: @card:WVR-005 @api @ui @op:Waiver.listWaiversToSign @op:Waiver.signWaiver @guest @negative
        // Given Ana Ruiz is signed in to the portal with "Warehouse Waiver" version 2 open to sign
        // And an admin activates version 3 while Ana is reading
        // When Ana taps Sign
        // Then the step shows the message for "PW_Error_Wvr_Text_Changed"
        // And the page shows the version 3 text to read and sign
    });

    test.fixme('Waivers sends a signed-out visitor to Sign in @card:WVR-005', { tag: '@ui' }, async () => {
        // Tags: @card:WVR-005 @ui @guest @security
        // Given nobody is signed in to the portal
        // When a visitor opens Waivers
        // Then the portal shows Sign in
        // And no signed-in operation is called
    });

    test.fixme('An expired session on Waivers goes back to Sign in @card:WVR-005', { tag: '@ui' }, async () => {
        // Tags: @card:WVR-005 @ui @op:Waiver.listWaiversToSign @guest @negative @security
        // Given Ana Ruiz is signed in to the portal
        // And Ana's session expires while Waivers is open
        // When Ana reloads Waivers
        // Then listWaiversToSign answers status 401
        // And the portal clears the stored session and shows the message for "PW_Error_Not_Authorized" with Sign in
        // And the session key never appears in the page address, in the browser history, or in a log line
    });

    test.fixme('A list of 200 waivers to sign stays usable @card:WVR-005', { tag: '@ui' }, async () => {
        // Tags: @card:WVR-005 @ui @op:Waiver.listWaiversToSign @guest @bulk
        // Given a group leader with 200 waivers to sign for the people they sign for
        // And the group leader is signed in to the portal
        // When the group leader opens Waivers
        // Then the list shows them a page at a time, sorted by name
        // And every page and row can be reached with the keyboard alone
    });

    test.fixme(
        'Signing a waiver works on a phone, zoomed in, and with the keyboard alone @card:WVR-005',
        { tag: '@ui' },
        async () => {
            // Tags: @card:WVR-005 @ui @guest @a11y
            // Given Ana Ruiz is signed in to the portal with "Warehouse Waiver" to sign
            // When Ana signs it at 320 pixels wide, and again with the browser zoomed to 200%, using only the keyboard
            // Then nothing is cut off and nothing scrolls sideways
            // And she can sign by typing her name without drawing a mark with a mouse
            // And every control is reachable with Tab and shows a visible focus ring
            // And axe finds no WCAG 2.1 AA violations
        }
    );
});
