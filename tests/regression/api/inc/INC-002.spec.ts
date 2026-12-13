// Regression script for INC-002 (API, through the Apex REST resources): Incidents service: surveys.
// Skeleton written by tools/generators/regression from the @card:INC-002 scenarios in
// score/acceptance/inc.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('INC-002 Incidents service: surveys', () => {
    test.fixme('Surveys waiting for the signed-in volunteer @card:INC-002', { tag: '@api' }, async () => {
        // Tags: @card:INC-002 @api @op:Incidents.listMySurveys @guest
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a volunteer "Ava Reed"
        // And "Ava Reed" has an Assignment on a Shift "Friday Pack" that ended yesterday with Status "Completed"
        // And "Ava Reed" has an Assignment on a Shift "Thursday Pack" that ended 2 days ago with Status "Completed" and a Survey Response already saved
        // And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
        // When "Ava Reed" posts to portwood/v1/incidents/listMySurveys
        // Then the answer is HTTP 200 with 1 SurveyPrompt
        // And that SurveyPrompt has subjectKind "Shift" and subjectName "Friday Pack"
    });

    test.fixme(
        "Store the signed-in volunteer's rating for a shift or event they served @card:INC-002",
        { tag: '@api' },
        async () => {
            // Tags: @card:INC-002 @api @op:Incidents.submitSurvey @guest
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Location "North Warehouse" with Time Zone "America/Chicago"
            // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And a volunteer "Ava Reed"
            // And "Ava Reed" has an Assignment on a Shift "Friday Pack" in Program "Food Bank" that ended yesterday with Status "Completed"
            // And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
            // When "Ava Reed" posts to portwood/v1/incidents/submitSurvey with:
            //   """json
            //   { "input": { "subjectId": "{Shift Friday Pack}", "rating": 5, "comment": "Great team." } }
            //   """
            // Then the answer is HTTP 200 with a SubmitResult whose accepted is true
            // And one Survey Response (PW_Survey_Response__c) is saved with:
            //   | field                      | value                   |
            //   | Person (PW_Contact__c)     | Ava Reed                |
            //   | Assignment (PW_Booking__c) | Ava Reed on Friday Pack |
            //   | Program (PW_Program__c)    | Food Bank               |
            //   | Rating (PW_Rating__c)      | 5                       |
            //   | Comments (PW_Comments__c)  | Great team.             |
            //   | Submitted On (PW_Submitted_On__c) | now              |
        }
    );

    test.fixme(
        'Submit survey is refused: You already answered this survey. Thank you! @card:INC-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:INC-002 @api @op:Incidents.submitSurvey @guest @negative
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Location "North Warehouse" with Time Zone "America/Chicago"
            // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And a volunteer "Ava Reed"
            // And "Ava Reed" has an Assignment on a Shift "Friday Pack" that ended yesterday with Status "Completed"
            // And "Ava Reed" already saved a Survey Response with Rating 4 for Shift "Friday Pack"
            // And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
            // When "Ava Reed" posts to portwood/v1/incidents/submitSurvey with rating 2 for Shift "Friday Pack"
            // Then the answer is HTTP 400 with label key "PW_Error_Inc_Already_Answered"
            // And "Ava Reed" still has exactly one Survey Response for Shift "Friday Pack", with Rating 4
        }
    );

    test.fixme('Submit survey is refused: Pick a rating from 1 to 5 @card:INC-002', { tag: '@api' }, async () => {
        // Tags: @card:INC-002 @api @op:Incidents.submitSurvey @guest @negative
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a volunteer "Ava Reed"
        // And "Ava Reed" has an Assignment on a Shift "Friday Pack" that ended yesterday with Status "Completed"
        // And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
        // And these cases, each tried on its own:
        //   | rating |
        //   | 0      |
        //   | 6      |
        //   | -1     |
        // When "Ava Reed" posts to portwood/v1/incidents/submitSurvey with rating the case's rating for Shift "Friday Pack"
        // Then the answer is HTTP 400 with label key "PW_Error_Inc_Bad_Rating"
        // And no Survey Response is saved
    });

    test.fixme('A volunteer cannot rate a shift they did not serve @card:INC-002', { tag: '@api' }, async () => {
        // Tags: @card:INC-002 @api @op:Incidents.submitSurvey @guest @negative @security
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a volunteer "Ava Reed"
        // And a Shift "Other Team Pack" that ended yesterday with no Assignment for "Ava Reed"
        // And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
        // When "Ava Reed" posts to portwood/v1/incidents/submitSurvey with rating 5 for Shift "Other Team Pack"
        // Then the answer is HTTP 401 with label key "PW_Error_Not_Authorized"
        // And no Survey Response is saved
    });

    test.fixme(
        'Incidents surveys refuses a missing, expired, or forged session @card:INC-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:INC-002 @api @op:Incidents.listMySurveys @op:Incidents.submitSurvey @guest @negative @security
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Location "North Warehouse" with Time Zone "America/Chicago"
            // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And a volunteer "Ava Reed"
            // And these cases, each tried on its own:
            //   | operation     | session                                                                |
            //   | listMySurveys | no session                                                             |
            //   | listMySurveys | a blank session                                                        |
            //   | listMySurveys | a portal session with Sign-In Type "Magic Link" that expired 1 minute ago |
            //   | listMySurveys | a portal session with Sign-In Type "Magic Link" that was revoked       |
            //   | listMySurveys | a forged session key that matches no Portal Session                    |
            //   | submitSurvey  | no session                                                             |
            //   | submitSurvey  | a portal session with Sign-In Type "Magic Link" that expired 1 minute ago |
            //   | submitSurvey  | a forged session key that matches no Portal Session                    |
            //   | submitSurvey  | a portal session with Sign-In Type "Kiosk" (no self scope)             |
            // And "Ava Reed" has the case's session
            // When the portal posts to portwood/v1/incidents/the case's operation with that session
            // Then the answer is HTTP 401 with label key "PW_Error_Not_Authorized"
            // And no query ran in the Incidents service
        }
    );

    test.fixme('Average ratings per program or lead, small groups hidden @card:INC-002', { tag: '@api' }, async () => {
        // Tags: @card:INC-002 @api @op:Incidents.getSatisfaction
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And the Portwood Settings Small Group Size is 10
        // And a Program "Tutoring" with Status "Active"
        // And 12 Survey Responses for Program "Food Bank" with Ratings averaging 4.5 submitted this month
        // And 3 Survey Responses for Program "Tutoring" submitted this month
        // When "Casey Coordinator" calls Incidents.getSatisfaction with:
        //   """json
        //   { "query": { "range": { "startDate": "{first day of this month}", "endDate": "{today}" }, "groupBy": "Program", "programIds": [] } }
        //   """
        // Then the call succeeds and returns these SatisfactionRows:
        //   | groupName | responses | averageRating | suppressed |
        //   | Food Bank | 12        | 4.5           | false      |
        //   | Tutoring  | 3         |               | true       |
    });

    test.fixme('Get satisfaction is refused when the range is missing @card:INC-002', { tag: '@api' }, async () => {
        // Tags: @card:INC-002 @api @op:Incidents.getSatisfaction @negative
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // When "Casey Coordinator" calls Incidents.getSatisfaction with no range and groupBy "Program"
        // Then the call is refused with "PW_Error_Validation"
    });

    test.fixme('Get satisfaction runs in user mode @card:INC-002', { tag: '@api' }, async () => {
        // Tags: @card:INC-002 @api @op:Incidents.getSatisfaction @negative @security
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Una Unlisted" with no Portwood permission set
        // And 12 Survey Responses for Program "Food Bank" submitted this month
        // When "Una Unlisted" calls Incidents.getSatisfaction for this month grouped by "Program"
        // Then the call returns no rows or is refused
    });

    test.fixme(
        'After shifts and events end, email the survey link to people who came @card:INC-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:INC-002 @api @op:Incidents.sendSurveyInvites @system
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Location "North Warehouse" with Time Zone "America/Chicago"
            // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And a volunteer "Ava Reed" with an Assignment on Shift "Saturday Sort" with Status "Completed"
            // And a volunteer "Ben Ortiz" with an Assignment on Shift "Saturday Sort" with Status "No Show"
            // And a volunteer "Cy Lane" with an Assignment on Shift "Saturday Sort" with Status "Cancelled"
            // And Shift "Saturday Sort" ended 1 hour ago
            // When the system calls Incidents.sendSurveyInvites with asOf now
            // Then the call returns 1
            // And a Message is logged for "Ava Reed" with Related Record ID set to Shift "Saturday Sort"
            // And no Message is logged for "Ben Ortiz" or "Cy Lane"
        }
    );

    test.fixme('Survey invites are sent only once @card:INC-002', { tag: '@api' }, async () => {
        // Tags: @card:INC-002 @api @op:Incidents.sendSurveyInvites @system
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a volunteer "Ava Reed" with an Assignment on Shift "Saturday Sort" with Status "Completed"
        // And Shift "Saturday Sort" ended 1 hour ago
        // And the system already called Incidents.sendSurveyInvites with asOf now
        // When the system calls Incidents.sendSurveyInvites again an hour later
        // Then the call returns 0
        // And "Ava Reed" has exactly one Message with template "PW_Survey_Invite" for Shift "Saturday Sort"
        // And her Assignment on Shift "Saturday Sort" has Survey Sent On set
    });

    test.fixme('The survey invite job handles 200 people in one batch @card:INC-002', { tag: '@api' }, async () => {
        // Tags: @card:INC-002 @api @op:Incidents.sendSurveyInvites @system @bulk
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And 200 volunteers each with an Assignment with Status "Completed" on Shifts that ended in the last hour
        // When PW_SurveyInviteJob runs one batch of 200
        // Then the batch uses at most 4 SOQL queries, 1 DML statement, and 5000 ms of CPU
        // And 200 survey invite Messages are logged
    });
});
