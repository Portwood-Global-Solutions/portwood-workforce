// Regression script for ASG-004 (API, through the Apex REST resources): Sign up for a shift.
// Skeleton written by tools/generators/regression from the @card:ASG-004 scenarios in
// score/acceptance/asg.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('ASG-004 Sign up for a shift', () => {
    test.fixme('A volunteer signs up for an open shift @card:ASG-004', { tag: '@api' }, async () => {
        // Tags: @card:ASG-004 @api @ui @op:Matching.recommendShifts @op:Assignment.claimShift @guest
        // Given an Active volunteer "Ana Ruiz" with a Valid waiver, signed in to the portal
        // And an open Shift "Saturday Food Sort" tomorrow with 3 Open Spots that matches Ana
        // When Ana opens Sign Up for Shifts and presses Sign up on "Saturday Food Sort"
        // Then the page says she is signed up and shows the shift time and place
        // And Ana has an Assignment on the shift with Status "Confirmed" and Source "Portal"
        // And a PW_Shift_Confirmation email is queued for Ana
    });

    test.fixme('A full shift offers the waitlist and shows the place @card:ASG-004', { tag: '@api' }, async () => {
        // Tags: @card:ASG-004 @api @ui @op:Assignment.claimShift @op:Waitlist.getMyWaitlistPlace @guest
        // Given an Active volunteer "Ana Ruiz" with a Valid waiver, signed in to the portal
        // And a full Shift "Sunday Pantry" tomorrow with 1 Waitlisted Assignment already
        // And Portwood Settings has Waitlists On checked
        // When Ana presses Join the waitlist on "Sunday Pantry"
        // Then Ana has an Assignment on the shift with Status "Waitlisted" and Waitlist Position 2
        // And the page says she is number 2 in line, with 1 person ahead of her
    });

    test.fixme('A missing waiver is shown with a link to sign it @card:ASG-004', { tag: '@api' }, async () => {
        // Tags: @card:ASG-004 @api @ui @op:Eligibility.checkMyEligibility @guest
        // Given an Active volunteer "Ana Ruiz" with no Waiver Signature, signed in to the portal
        // And an open Shift "Saturday Food Sort" tomorrow whose Role needs the Waiver Template "General Waiver 2027"
        // When Ana opens the shift on Sign Up for Shifts
        // Then the page says she needs to sign the waiver first, in plain words
        // And it shows a link to sign "General Waiver 2027"
        // And the Sign up button is not offered for that shift
        // And no Assignment is created
    });
});
