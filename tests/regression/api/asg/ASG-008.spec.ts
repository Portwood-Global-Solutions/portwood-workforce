// Regression script for ASG-008 (API, through the Apex REST resources): Assign someone with a guided flow.
// Skeleton written by tools/generators/regression from the @card:ASG-008 scenarios in
// score/acceptance/asg.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('ASG-008 Assign someone with a guided flow', () => {
    test.fixme('The flow assigns an eligible person @card:ASG-008', { tag: '@api' }, async () => {
        // Tags: @card:ASG-008 @api @ui @op:Eligibility.checkEligibility @op:Assignment.assignPeople
        // Given an eligible volunteer "Ana Ruiz"
        // And an open Shift "Saturday Food Sort" tomorrow with 3 Open Spots
        // And a coordinator has the flow PW_Assign_To_Shift open
        // When the coordinator picks Ana, picks "Saturday Food Sort" in the shift picker, and presses the blue button on each step
        // Then the flow reaches Finish
        // And Ana has an Assignment on the shift with Status "Confirmed"
    });

    test.fixme('An ineligible person sees the reason in the flow @card:ASG-008', { tag: '@api' }, async () => {
        // Tags: @card:ASG-008 @api @ui @op:Eligibility.checkEligibility
        // Given a volunteer "Ben Cole" with no Waiver Signature
        // And an open Shift "Saturday Food Sort" tomorrow whose Role needs the Waiver Template "General Waiver 2027"
        // And a coordinator has the flow PW_Assign_To_Shift open
        // When the coordinator picks Ben and the shift
        // Then the flow step shows the reason for "MissingWaiver" in plain words
        // And the flow does not assign Ben
        // And Ben has no Assignment on the shift
    });

    test.fixme('The flow works from a Contact quick action @card:ASG-008', { tag: '@api' }, async () => {
        // Tags: @card:ASG-008 @api @ui @op:Eligibility.checkEligibility @op:Assignment.assignPeople
        // Given an eligible volunteer "Ana Ruiz"
        // And an open Shift "Saturday Food Sort" tomorrow
        // And a coordinator has Ana's Contact record page open
        // When the coordinator starts the Assign to Shift quick action and picks the shift
        // Then the flow already has Ana as the person
        // And after the blue button on each step, Ana has an Assignment on the shift with Status "Confirmed"
    });
});
