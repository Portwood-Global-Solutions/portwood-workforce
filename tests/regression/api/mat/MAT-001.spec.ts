// Regression script for MAT-001 (API, through the Apex REST resources): Matching service: ranking.
// Skeleton written by tools/generators/regression from the @card:MAT-001 scenarios in
// score/acceptance/mat.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('MAT-001 Matching service: ranking', () => {
    test.fixme(
        'Rank eligible, free volunteers for a shift (the Fill a shift panel) @card:MAT-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:MAT-001 @api @op:Matching.rankCandidates
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Skill "Forklift" with Category "Skill"
            // And a Skill "Spanish" with Category "Language"
            // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
            // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
            // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And these active volunteers:
            //   | name      | Volunteer Skill (PW_Volunteer_Skill__c) | Availability (PW_Availability__c) | Shifts Completed | Last Shift Date |
            //   | Ava Reed  | Forklift, Expert                        | Saturday 08:00 to 13:00           | 20               | 14 days ago     |
            //   | Ben Ortiz | Forklift, Beginner                      | Saturday 08:00 to 13:00           | 2                | 200 days ago    |
            //   | Cy Lane   | none                                    | Monday 18:00 to 21:00             | 0                |                 |
            // And "Dee Park" is an active volunteer who already has a Confirmed Assignment on another Shift next Saturday from 10:00 to 11:00
            // When "Casey Coordinator" calls Matching.rankCandidates with:
            //   """json
            //   { "shiftId": "{Shift Saturday Delivery}", "limitCount": 10 }
            //   """
            // Then the call succeeds and returns MatchCandidates in this order:
            //   | name      | eligible |
            //   | Ava Reed  | true     |
            //   | Ben Ortiz | true     |
            //   | Cy Lane   | true     |
            // And each MatchCandidate has score equal to the sum of skillScore, availabilityScore, distanceScore, reliabilityScore, and recencyScore
            // And "Ava Reed" has a higher skillScore and recencyScore than "Ben Ortiz"
            // And "Dee Park" is not returned
            // And no record was saved
        }
    );

    test.fixme('Ranking gives the same answer every time @card:MAT-001', { tag: '@api' }, async () => {
        // Tags: @card:MAT-001 @api @op:Matching.rankCandidates
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Skill "Forklift" with Category "Skill"
        // And a Skill "Spanish" with Category "Language"
        // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
        // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
        // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And 5 active volunteers with Skill "Forklift" and Saturday morning Availability
        // When "Casey Coordinator" calls Matching.rankCandidates for Shift "Saturday Delivery" with limitCount 5 three times
        // Then all three answers list the same people in the same order with the same scores
    });

    test.fixme(
        'Rank candidates is refused for a shift that does not exist @card:MAT-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:MAT-001 @api @op:Matching.rankCandidates @negative
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Skill "Forklift" with Category "Skill"
            // And a Skill "Spanish" with Category "Language"
            // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
            // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
            // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // When "Casey Coordinator" calls Matching.rankCandidates with the Id of a deleted Shift and limitCount 10
            // Then the call is refused with "PW_Error_Not_Found"
        }
    );

    test.fixme('Rank candidates is refused for a bad limit @card:MAT-001', { tag: '@api' }, async () => {
        // Tags: @card:MAT-001 @api @op:Matching.rankCandidates @negative
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Skill "Forklift" with Category "Skill"
        // And a Skill "Spanish" with Category "Language"
        // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
        // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
        // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And these cases, each tried on its own:
        //   | limit |
        //   | 0     |
        //   | -5    |
        //   | 201   |
        // When "Casey Coordinator" calls Matching.rankCandidates for Shift "Saturday Delivery" with limitCount the case's limit
        // Then the call is refused with "PW_Error_Validation"
    });

    test.fixme('Rank candidates runs in user mode @card:MAT-001', { tag: '@api' }, async () => {
        // Tags: @card:MAT-001 @api @op:Matching.rankCandidates @negative @security
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Skill "Forklift" with Category "Skill"
        // And a Skill "Spanish" with Category "Language"
        // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
        // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
        // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Una Unlisted" with no Portwood permission set
        // And 5 active volunteers with Skill "Forklift"
        // When "Una Unlisted" calls Matching.rankCandidates for Shift "Saturday Delivery" with limitCount 10
        // Then the call returns no candidates or is refused
        // And no record was saved
    });

    test.fixme(
        'Score given volunteers for a shift, for coverage waves and auto-fill @card:MAT-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:MAT-001 @api @op:Matching.rankCandidates @op:Matching.scoreForShift @system
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Skill "Forklift" with Category "Skill"
            // And a Skill "Spanish" with Category "Language"
            // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
            // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
            // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And active volunteers "Ava Reed" with Skill "Forklift" and "Cy Lane" with no skills
            // When the system calls Matching.scoreForShift with:
            //   """json
            //   { "shiftId": "{Shift Saturday Delivery}", "contactIds": ["{Contact Ava Reed}", "{Contact Cy Lane}"] }
            //   """
            // Then the call returns 2 MatchCandidates, one for each Contact asked about
            // And the scores match what Matching.rankCandidates gives the same two people for Shift "Saturday Delivery"
        }
    );

    test.fixme('Score for shift is refused for more than 200 people @card:MAT-001', { tag: '@api' }, async () => {
        // Tags: @card:MAT-001 @api @op:Matching.scoreForShift @system @negative
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Skill "Forklift" with Category "Skill"
        // And a Skill "Spanish" with Category "Language"
        // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
        // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
        // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And 201 active volunteers
        // When the system calls Matching.scoreForShift for Shift "Saturday Delivery" with all 201 Contact Ids
        // Then the call is refused with "PW_Error_Too_Many"
    });

    test.fixme(
        'Score for shift is refused for a shift that does not exist @card:MAT-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:MAT-001 @api @op:Matching.scoreForShift @system @negative
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Skill "Forklift" with Category "Skill"
            // And a Skill "Spanish" with Category "Language"
            // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
            // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
            // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // When the system calls Matching.scoreForShift with the Id of a deleted Shift and one Contact Id
            // Then the call is refused with "PW_Error_Not_Found"
        }
    );

    test.fixme('Score 200 volunteers for one shift in one call @card:MAT-001', { tag: '@api' }, async () => {
        // Tags: @card:MAT-001 @api @op:Matching.scoreForShift @system @bulk
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Skill "Forklift" with Category "Skill"
        // And a Skill "Spanish" with Category "Language"
        // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
        // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
        // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And 200 active volunteers, each with Skill "Forklift" and 2 Availability rows
        // When the system calls Matching.scoreForShift for Shift "Saturday Delivery" with all 200 Contact Ids
        // Then the call returns 200 MatchCandidates
        // And the call uses at most 7 SOQL queries, 0 DML statements, and 4000 ms of CPU
    });

    test.fixme(
        'Email chosen volunteers a one-click invite; the first yes takes the spot @card:MAT-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:MAT-001 @api @op:Matching.inviteCandidates
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Skill "Forklift" with Category "Skill"
            // And a Skill "Spanish" with Category "Language"
            // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
            // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
            // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And active volunteers "Ava Reed", "Ben Ortiz", and "Cy Lane", each with an email address
            // When "Casey Coordinator" calls Matching.inviteCandidates with:
            //   """json
            //   {
            //     "invite": {
            //       "shiftId": "{Shift Saturday Delivery}",
            //       "contactIds": ["{Contact Ava Reed}", "{Contact Ben Ortiz}", "{Contact Cy Lane}"],
            //       "personalNote": "We need drivers this Saturday."
            //     }
            //   }
            //   """
            // Then the call succeeds and returns an InviteResult with invited 3 and skipped 0
            // And a Message with Channel "Email" is logged for "Ava Reed", "Ben Ortiz", and "Cy Lane" with Related Record ID set to Shift "Saturday Delivery"
            // And no Assignment is created on Shift "Saturday Delivery"
        }
    );

    test.fixme('Invites skip people with no email address @card:MAT-001', { tag: '@api' }, async () => {
        // Tags: @card:MAT-001 @api @op:Matching.inviteCandidates
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Skill "Forklift" with Category "Skill"
        // And a Skill "Spanish" with Category "Language"
        // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
        // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
        // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And an active volunteer "Ava Reed" with an email address
        // And an active volunteer "Ned Nomail" with no email address
        // When "Casey Coordinator" calls Matching.inviteCandidates for Shift "Saturday Delivery" with "Ava Reed" and "Ned Nomail"
        // Then the call returns an InviteResult with invited 1 and skipped 1
        // And no Message is logged for "Ned Nomail"
    });

    test.fixme('Invite candidates is refused when the shift is full @card:MAT-001', { tag: '@api' }, async () => {
        // Tags: @card:MAT-001 @api @op:Matching.inviteCandidates @negative
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Skill "Forklift" with Category "Skill"
        // And a Skill "Spanish" with Category "Language"
        // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
        // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
        // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And Shift "Saturday Delivery" has 3 Confirmed Assignments and People Needed 3
        // When "Casey Coordinator" calls Matching.inviteCandidates for Shift "Saturday Delivery" with one active volunteer
        // Then the call is refused with "PW_Error_Asg_Shift_Full"
        // And no Message is logged
    });

    test.fixme(
        'Invite candidates is refused for a shift that does not exist @card:MAT-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:MAT-001 @api @op:Matching.inviteCandidates @negative
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Skill "Forklift" with Category "Skill"
            // And a Skill "Spanish" with Category "Language"
            // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
            // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
            // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // When "Casey Coordinator" calls Matching.inviteCandidates with the Id of a deleted Shift and one active volunteer
            // Then the call is refused with "PW_Error_Not_Found"
        }
    );

    test.fixme('Invite candidates is refused for more than 200 people @card:MAT-001', { tag: '@api' }, async () => {
        // Tags: @card:MAT-001 @api @op:Matching.inviteCandidates @negative
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Skill "Forklift" with Category "Skill"
        // And a Skill "Spanish" with Category "Language"
        // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
        // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
        // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And 201 active volunteers
        // When "Casey Coordinator" calls Matching.inviteCandidates for Shift "Saturday Delivery" with all 201 Contact Ids
        // Then the call is refused with "PW_Error_Too_Many"
    });

    test.fixme(
        'Take the spot from an invite link; later yeses get a thank-you and other shifts @card:MAT-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:MAT-001 @api @op:Matching.acceptInvite @public
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Skill "Forklift" with Category "Skill"
            // And a Skill "Spanish" with Category "Language"
            // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
            // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
            // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And Shift "Saturday Delivery" has 2 Confirmed Assignments and People Needed 3
            // And "Ava Reed" and "Ben Ortiz" were invited to Shift "Saturday Delivery" and each got an invite link
            // And "Ava Reed" is eligible for Shift "Saturday Delivery"
            // When "Ava Reed"'s invite key is posted to portwood/v1/matching/acceptInvite with no session:
            //   """json
            //   { "inviteKey": "{invite key for Ava Reed}" }
            //   """
            // Then the answer is HTTP 200 with an AssignmentResult whose status is "Confirmed"
            // And "Ava Reed" has an Assignment (PW_Assignment__c) on Shift "Saturday Delivery" with Status "Confirmed"
            // And an "Assignment Changed" event (PW_Assignment_Changed__e) is published with Person ID "Ava Reed" and New Status "Confirmed"
            // And the answer holds only the AssignmentResult fields and no other record data
        }
    );

    test.fixme(
        'Accept invite is refused: Thanks! Someone else took this spot first. Here are other shifts that need you @card:MAT-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:MAT-001 @api @op:Matching.acceptInvite @public @negative
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Skill "Forklift" with Category "Skill"
            // And a Skill "Spanish" with Category "Language"
            // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
            // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
            // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And Shift "Saturday Delivery" has 2 Confirmed Assignments and People Needed 3
            // And "Ava Reed" and "Ben Ortiz" were invited to Shift "Saturday Delivery" and each got an invite link
            // And "Ava Reed" already took the last spot from her invite link
            // When "Ben Ortiz"'s invite key is posted to portwood/v1/matching/acceptInvite with no session
            // Then the answer is HTTP 400 with label key "PW_Error_Mat_Invite_Taken"
            // And "Ben Ortiz" has no Assignment on Shift "Saturday Delivery"
            // And a thank-you Message is logged for "Ben Ortiz" that lists other open shifts
        }
    );

    test.fixme('Accept invite is refused: This invite has expired @card:MAT-001', { tag: '@api' }, async () => {
        // Tags: @card:MAT-001 @api @op:Matching.acceptInvite @public @negative
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Skill "Forklift" with Category "Skill"
        // And a Skill "Spanish" with Category "Language"
        // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
        // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
        // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And "Ava Reed" was invited to Shift "Saturday Delivery" and her invite has expired
        // When "Ava Reed"'s invite key is posted to portwood/v1/matching/acceptInvite with no session
        // Then the answer is HTTP 400 with label key "PW_Error_Mat_Invite_Expired"
        // And "Ava Reed" has no Assignment on Shift "Saturday Delivery"
    });

    test.fixme(
        'Accept invite is refused when the volunteer is no longer eligible @card:MAT-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:MAT-001 @api @op:Matching.acceptInvite @public @negative
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Skill "Forklift" with Category "Skill"
            // And a Skill "Spanish" with Category "Language"
            // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
            // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
            // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And "Ava Reed" was invited to Shift "Saturday Delivery"
            // And since then "Ava Reed" took a Confirmed Assignment on another Shift at the same time
            // When "Ava Reed"'s invite key is posted to portwood/v1/matching/acceptInvite with no session
            // Then the answer is HTTP 400 with label key "PW_Error_Asg_Not_Eligible"
            // And "Ava Reed" has no Assignment on Shift "Saturday Delivery"
        }
    );

    test.fixme('A made-up invite key takes no spot @card:MAT-001', { tag: '@api' }, async () => {
        // Tags: @card:MAT-001 @api @op:Matching.acceptInvite @public @negative
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Skill "Forklift" with Category "Skill"
        // And a Skill "Spanish" with Category "Language"
        // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
        // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
        // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // When a random 64-character key is posted to portwood/v1/matching/acceptInvite with no session
        // Then the answer is HTTP 400 with label key "PW_Error_Mat_Invite_Expired"
        // And no Assignment is created
    });

    test.fixme('Accept invite is rate limited per email and IP @card:MAT-001', { tag: '@api' }, async () => {
        // Tags: @card:MAT-001 @api @op:Matching.acceptInvite @public @negative
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Skill "Forklift" with Category "Skill"
        // And a Skill "Spanish" with Category "Language"
        // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
        // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
        // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And "Ava Reed" was invited to Shift "Saturday Delivery"
        // And the invite links from one IP address have already been tried up to the limit in this window
        // When "Ava Reed"'s invite key is posted to portwood/v1/matching/acceptInvite from that IP address
        // Then the answer is HTTP 429 with label key "PW_Error_Rate_Limited"
        // And no Assignment is created
    });

    test.fixme(
        'Shifts suggested to the signed-in volunteer from the same scoring @card:MAT-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:MAT-001 @api @op:Matching.recommendShifts @guest
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Skill "Forklift" with Category "Skill"
            // And a Skill "Spanish" with Category "Language"
            // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
            // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
            // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And an active volunteer "Ava Reed" with Skill "Forklift" and Saturday 08:00 to 13:00 Availability
            // And a Role "Greeter" in Program "Food Bank" with a Shift "Monday Greeting" next Monday from 18:00 to 20:00
            // And a Shift "Past Delivery" for Role "Driver" that ended yesterday
            // And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
            // When "Ava Reed" posts to portwood/v1/matching/recommendShifts with:
            //   """json
            //   { "limitCount": 5, "chapters": "All" }
            //   """
            // Then the answer is HTTP 200 with RecommendedShifts whose first shiftId is Shift "Saturday Delivery"
            // And each RecommendedShift has a reasonKey and openSpots greater than 0
            // And "Past Delivery" is not suggested
            // And no shift "Ava Reed" is already booked on is suggested
        }
    );

    test.fixme('Recommend shifts is refused for a bad limit @card:MAT-001', { tag: '@api' }, async () => {
        // Tags: @card:MAT-001 @api @op:Matching.recommendShifts @guest @negative
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Skill "Forklift" with Category "Skill"
        // And a Skill "Spanish" with Category "Language"
        // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
        // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
        // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And an active volunteer "Ava Reed"
        // And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
        // When "Ava Reed" posts to portwood/v1/matching/recommendShifts with limitCount 0
        // Then the answer is HTTP 400 with label key "PW_Error_Validation"
    });

    test.fixme(
        'Recommendations never show invite-only shifts the volunteer was not invited to @card:MAT-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:MAT-001 @api @op:Matching.recommendShifts @guest
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Skill "Forklift" with Category "Skill"
            // And a Skill "Spanish" with Category "Language"
            // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
            // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
            // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And an active volunteer "Ava Reed" with Skill "Forklift"
            // And a Shift "Private Delivery" for Role "Driver" with Who Can See It "Invite Only" and no Invite for "Ava Reed"
            // And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
            // When "Ava Reed" posts to portwood/v1/matching/recommendShifts with limitCount 50
            // Then "Private Delivery" is not in the answer
        }
    );

    test.fixme(
        'Recommended shifts can keep to the chapters a volunteer follows @card:MAT-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:MAT-001 @api @op:Matching.recommendShifts @guest
            // Given the default Portwood Settings with Chapters On checked
            // And a Chapter "North" with a Program "Food Bank" and a Chapter "South" with a Program "Tutoring"
            // And open Shifts next week in Program "Food Bank" and in Program "Tutoring"
            // And a volunteer "Ava Reed" who follows Chapter "North"
            // And "Ava Reed" has a portal session
            // When "Ava Reed" posts to portwood/v1/matching/recommendShifts with limitCount 10 and chapters "Followed"
            // Then every RecommendedShift is in Program "Food Bank"
            // And with chapters "All" the answer also holds shifts in Program "Tutoring"
        }
    );

    test.fixme(
        'Matching ranking refuses a missing, expired, or forged session @card:MAT-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:MAT-001 @api @op:Matching.recommendShifts @guest @negative @security
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Skill "Forklift" with Category "Skill"
            // And a Skill "Spanish" with Category "Language"
            // And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
            // And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
            // And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And an active volunteer "Ava Reed"
            // And these cases, each tried on its own:
            //   | session                                                                    |
            //   | no session                                                                 |
            //   | a blank session                                                            |
            //   | a portal session with Sign-In Type "Magic Link" that expired 1 minute ago  |
            //   | a portal session with Sign-In Type "Magic Link" that was revoked           |
            //   | a forged session key that matches no Portal Session                        |
            //   | a portal session with Sign-In Type "Kiosk" (no self scope)                 |
            // And "Ava Reed" has the case's session
            // When the portal posts to portwood/v1/matching/recommendShifts with that session and limitCount 5
            // Then the answer is HTTP 401 with label key "PW_Error_Not_Authorized"
            // And no query ran in the Matching service
        }
    );
});
