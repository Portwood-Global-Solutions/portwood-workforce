// Regression script for ASG-004 (UI, through the screens): Sign up for a shift.
// Skeleton written by tools/generators/regression from the @card:ASG-004 scenarios in
// score/acceptance/asg.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('ASG-004 Sign up for a shift', () => {
    test.fixme('A volunteer signs up for an open shift @card:ASG-004', { tag: '@ui' }, async () => {
        // Tags: @card:ASG-004 @api @ui @op:ShiftGeneration.listOpenShifts @op:Assignment.claimShift @guest
        // Given an Active volunteer "Ana Ruiz" with a Valid waiver, signed in to the portal
        // And an open public Shift "Saturday Food Sort" tomorrow with 3 Open Spots
        // When Ana opens Sign Up for Shifts and presses Sign up on "Saturday Food Sort"
        // Then the page says she is signed up and shows the shift time and place
        // And Ana has an Assignment on the shift with Status "Confirmed" and Source "Portal"
        // And a PW_Shift_Confirmation email is queued for Ana
    });

    test.fixme('A full shift offers the waitlist and shows the place @card:ASG-004', { tag: '@ui' }, async () => {
        // Tags: @card:ASG-004 @api @ui @op:Assignment.claimShift @op:Waitlist.getMyWaitlistPlace @guest
        // Given an Active volunteer "Ana Ruiz" with a Valid waiver, signed in to the portal
        // And a full Shift "Sunday Pantry" tomorrow with 1 Waitlisted Assignment already
        // And Portwood Settings has Waitlists On checked
        // When Ana presses Join the waitlist on "Sunday Pantry"
        // Then Ana has an Assignment on the shift with Status "Waitlisted" and Waitlist Position 2
        // And the page says she is number 2 in line, with 1 person ahead of her
    });

    test.fixme('A missing waiver is shown with a link to sign it @card:ASG-004', { tag: '@ui' }, async () => {
        // Tags: @card:ASG-004 @api @ui @op:Eligibility.checkMyEligibility @guest
        // Given an Active volunteer "Ana Ruiz" with no Waiver Signature, signed in to the portal
        // And an open Shift "Saturday Food Sort" tomorrow whose Role needs the Waiver Template "General Waiver 2027"
        // When Ana opens the shift on Sign Up for Shifts
        // Then the page says she needs to sign the waiver first, in plain words
        // And it shows a link to sign "General Waiver 2027"
        // And the Sign up button is not offered for that shift
        // And no Assignment is created
    });

    test.fixme('Sign up shows the overlap message on the page @card:ASG-004', { tag: '@ui' }, async () => {
        // Tags: @card:ASG-004 @ui @op:Assignment.claimShift @guest @negative
        // Given Ana is signed in and has Sign Up for Shifts open
        // And the claimShift call fails with "PW_Error_Asg_Overlap"
        // When Ana presses Sign up on a shift
        // Then the page shows the message for "PW_Error_Asg_Overlap" in plain words
        // And the page shows the same way for "PW_Error_Asg_Not_Eligible", "PW_Error_Not_Found", and "PW_Error_Validation"
    });

    test.fixme('Sign up for shifts with no session goes to Sign in @card:ASG-004', { tag: '@ui' }, async () => {
        // Tags: @card:ASG-004 @ui @guest @security
        // Given no portal session is stored in the browser
        // When a person opens Sign Up for Shifts
        // Then the page sends them to Sign in
        // And no signed-in operation is called
        // And when a signed-in call answers 401, the stored session is cleared and Sign in is shown
        // And the session is sent only in the POST body, never in a URL or a log line
    });

    test.fixme(
        'Sign up for shifts works by keyboard, on a small phone, and zoomed in @card:ASG-004',
        { tag: '@ui' },
        async () => {
            // Tags: @card:ASG-004 @ui @guest @a11y
            // Given Ana is signed in and has Sign Up for Shifts open with 3 shifts
            // When Ana signs up for a shift using only the keyboard at 320 px wide and again at 200% zoom
            // Then every control is reachable with visible focus and nothing is cut off
            // And axe finds no WCAG 2.1 AA violations
        }
    );

    test.fixme('A list of 200 open shifts stays usable @card:ASG-004', { tag: '@ui' }, async () => {
        // Tags: @card:ASG-004 @ui @op:ShiftGeneration.listOpenShifts @guest @bulk
        // Given Ana is signed in and 200 open public shifts are listed
        // When Ana opens Sign Up for Shifts
        // Then the list is paged and can be sorted by date
        // And every shift can be reached by keyboard
    });
});
