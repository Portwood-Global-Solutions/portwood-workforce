// Regression script for ASG-014 (API, through the Apex REST resources): Portal assignment service: shifts I lead.
// Skeleton written by tools/generators/regression from the @card:ASG-014 scenarios in
// score/acceptance/asg.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('ASG-014 Portal assignment service: shifts I lead', () => {
    test.fixme('The shifts a lead leads, soonest first @card:ASG-014', { tag: '@api' }, async () => {
        // Tags: @card:ASG-014 @api @op:Assignment.listMyLedShifts @lead
        // Given Shifts "Saturday Food Sort" in 3 days and "Tuesday Pantry" tomorrow whose Lead Volunteer is "Lee Grant"
        // And a Shift "Sunday Pantry" tomorrow whose Lead Volunteer is "Kim Ono"
        // And Lee is signed in with lead tools
        // When Lee lists the shifts they lead from today to 7 days from today
        // Then the answer has 2 ShiftViews: "Tuesday Pantry" and then "Saturday Food Sort"
        // And it never includes "Sunday Pantry"
        // And the call stays within 2 SOQL queries and 0 DML statements
    });

    test.fixme('Shifts I lead is refused for a range over 31 days @card:ASG-014', { tag: '@api' }, async () => {
        // Tags: @card:ASG-014 @api @op:Assignment.listMyLedShifts @lead @negative
        // Given a shift lead "Lee Grant" signed in with lead tools
        // When Lee lists the shifts they lead from today to 32 days from today
        // Then the call is refused with "PW_Error_Validation" and status 400
    });
});
