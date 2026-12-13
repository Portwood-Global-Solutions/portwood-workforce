// Regression script for HRS-008 (UI, through the screens): Check yourself in with a QR code.
// Skeleton written by tools/generators/regression from the @card:HRS-008 scenarios in
// score/acceptance/hrs.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('HRS-008 Check yourself in with a QR code', () => {
    test.fixme('A volunteer scans the code and is checked in @card:HRS-008', { tag: '@ui' }, async () => {
        // Tags: @card:HRS-008 @api @ui @op:Hours.selfCheckIn @guest
        // Given a Shift "Saturday Food Sort" today from 9:00 to 12:00 with Check-In Code "SORT-7Q2X" at a Location with no Check-In Distance
        // And a Confirmed Assignment on it for "Ana Ruiz"
        // And Ana is signed in to the portal
        // When Ana opens the check-in link from the QR code, checks the shift name, and taps Check in
        // Then the page says she is checked in for Saturday Food Sort
        // And Ana's Assignment has Status "Checked In"
    });

    test.fixme('A code for another day is refused @card:HRS-008', { tag: '@ui' }, async () => {
        // Tags: @card:HRS-008 @api @ui @op:Hours.selfCheckIn @guest @negative
        // Given a Shift "Sunday Pantry" tomorrow with Check-In Code "PANTRY-4K9M" and a Confirmed Assignment for "Ana Ruiz"
        // And Ana is signed in to the portal
        // When Ana scans the Sunday Pantry code today and taps Check in
        // Then the page shows the message for "PW_Error_Hrs_Shift_Not_Today" in plain words
        // And Ana's Assignment still has Status "Confirmed"
    });

    test.fixme('Checking in far from the site is refused @card:HRS-008', { tag: '@ui' }, async () => {
        // Tags: @card:HRS-008 @api @ui @op:Hours.selfCheckIn @guest @negative
        // Given a Shift today at a Location with a Check-In Distance of 150 meters, Check-In Code "SORT-7Q2X", and a Confirmed Assignment for "Ana Ruiz"
        // And Ana is signed in to the portal and her phone reports a point 2 kilometers away
        // When Ana scans the code and taps Check in
        // Then the page shows the message for "PW_Error_Hrs_Too_Far" in plain words
        // And Ana's Assignment still has Status "Confirmed"
    });

    test.fixme('Self check-in with no session goes to Sign in @card:HRS-008', { tag: '@ui' }, async () => {
        // Tags: @card:HRS-008 @ui @guest @negative @security
        // Given no portal session is stored in the browser
        // When someone opens the check-in link from the QR code
        // Then the page sends them to Sign in and keeps the code to use after sign-in
        // And selfCheckIn is not called
        // And the code and session never appear in a log line
    });

    test.fixme(
        'Self check-in works by keyboard, at 320 px, and at 200% zoom @card:HRS-008',
        { tag: '@ui' },
        async () => {
            // Tags: @card:HRS-008 @ui @guest @a11y
            // Given Ana is signed in to the portal with a check-in link open
            // When Ana checks in using only the keyboard, at 320 px wide and at 200% zoom
            // Then every control is reachable with visible focus and nothing is cut off
            // And axe finds no WCAG 2.1 AA violations
        }
    );
});
