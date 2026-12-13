// Regression script for PLC-004 (UI, through the screens): End a placement from its record.
// Skeleton written by tools/generators/regression from the @card:PLC-004 scenarios in
// score/acceptance/plc.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PLC-004 End a placement from its record', () => {
    test.fixme('A placement ends with a reason @card:PLC-004', { tag: '@ui' }, async () => {
        // Tags: @card:PLC-004 @api @ui @op:Placements.endPlacement
        // Given the default Portwood Settings
        // And a Program "Youth Mentoring" with Status "Active"
        // And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And a Placement "P-1" for "Ava Reed" in Role "Mentor" with Status "Active"
        // And "Casey Coordinator" is signed in to Salesforce
        // When "Casey Coordinator" opens Placement "P-1" from the Placements list view, clicks the End Placement action, picks today, picks the reason "Moved Away", and clicks the blue button
        // Then the action closes and the record shows Status "Ended" and End Date today
        // And Placement "P-1" has End Reason "Moved Away"
    });

    test.fixme('An ended placement cannot end again @card:PLC-004', { tag: '@ui' }, async () => {
        // Tags: @card:PLC-004 @api @ui @op:Placements.endPlacement
        // Given the default Portwood Settings
        // And a Program "Youth Mentoring" with Status "Active"
        // And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And a Placement "P-1" for "Ava Reed" in Role "Mentor" with Status "Ended" and End Date 10 days ago
        // And "Casey Coordinator" is signed in to Salesforce
        // When "Casey Coordinator" opens the End Placement action on Placement "P-1"
        // Then the action says the placement has already ended and offers no blue button
        // And Placement "P-1" keeps End Date 10 days ago
    });

    test.fixme('The person is thanked @card:PLC-004', { tag: '@ui' }, async () => {
        // Tags: @card:PLC-004 @api @ui @op:Placements.endPlacement
        // Given the default Portwood Settings
        // And a Program "Youth Mentoring" with Status "Active"
        // And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And a Placement "P-1" for "Ava Reed" in Role "Mentor" with Status "Active"
        // And "Casey Coordinator" is signed in to Salesforce
        // When "Casey Coordinator" ends Placement "P-1" with the End Placement action and the reason "Term Complete"
        // Then a thank-you Message with template PW_Placement_Thank_You is logged for "Ava Reed" with Related Record ID set to Placement "P-1"
        // And Placement "P-1" has Status "Completed" and Thanked On (PW_Thanked_On__c) set
        // And ending it again sends no second thank-you
    });

    test.fixme('The end placement action shows refusals in plain words @card:PLC-004', { tag: '@ui' }, async () => {
        // Tags: @card:PLC-004 @ui @op:Placements.endPlacement @negative
        // Given the default Portwood Settings
        // And a Program "Youth Mentoring" with Status "Active"
        // And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And these cases, each tried on its own:
        //   | labelKey            | message                                                 |
        //   | PW_Error_Not_Found  | We couldn't find that. It may have been removed.        |
        //   | PW_Error_Validation | Something needs a fix. Check the answers marked in red. |
        // And Placements.endPlacement is set to fail with the case's labelKey
        // When "Casey Coordinator" ends Placement "P-1" with the End Placement action
        // Then the action shows the case's message
    });

    test.fixme(
        'The end placement action links to the Console and passes accessibility checks @card:PLC-004',
        { tag: '@ui' },
        async () => {
            // Tags: @card:PLC-004 @ui @op:Placements.endPlacement @a11y
            // Given the default Portwood Settings
            // And a Program "Youth Mentoring" with Status "Active"
            // And a Role "Mentor" in Program "Youth Mentoring" with Kind of Role "Ongoing"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a staff user "Morgan Supervisor" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with Volunteer Status "Active"
            // When "Casey Coordinator" opens the End Placement action on Placement "P-1"
            // Then the "Open in Console" link points at "#/placements" for Placement "P-1"
            // And the action is usable by keyboard only and the sa11y check finds no violations
        }
    );
});
