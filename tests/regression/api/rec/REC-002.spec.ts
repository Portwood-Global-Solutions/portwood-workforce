// Regression script for REC-002 (API, through the Apex REST resources): Recognition service: views.
// Skeleton written by tools/generators/regression from the @card:REC-002 scenarios in
// score/acceptance/rec.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('REC-002 Recognition service: views', () => {
    test.fixme("One volunteer's milestones and badges (Volunteer 360) @card:REC-002", { tag: '@api' }, async () => {
        // Tags: @card:REC-002 @api @op:Recognition.getRecognition
        // Given a coordinator
        // And milestones "50 Hours" at 50 hours, "100 Hours" at 100 hours, and "250 Hours" at 250 hours
        // And a volunteer "Ana Ruiz" with Lifetime Hours 104
        //   """
        //   Contact.PW_Lifetime_Hours__c = 104
        //   """
        // And Ana reached "50 Hours" 3 months ago and "100 Hours" last week
        // And Ana earned the badges "Half Century" 3 months ago and "Century" last week
        // When the coordinator opens Ana's recognition
        // Then the answer is a RecognitionSummary for Ana
        // And its milestones are "50 Hours" and "100 Hours", each with the date it was reached
        // And its badges are "Half Century" and "Century", each with an iconKey and the date it was earned
        // And nextMilestoneName is "250 Hours" and hoursToNext is 146
    });

    test.fixme('Recognition for a person who was deleted is refused @card:REC-002', { tag: '@api' }, async () => {
        // Tags: @card:REC-002 @api @op:Recognition.getRecognition @negative
        // Given a coordinator
        // And a person "Gone Person" who was deleted
        // When the coordinator opens Gone Person's recognition
        // Then the call is refused with "PW_Error_Not_Found"
    });

    test.fixme(
        'Recognition shows nothing to a user without a Portwood permission set @card:REC-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:REC-002 @api @op:Recognition.getRecognition @negative @security
            // Given a user with no Portwood permission set
            // And a volunteer "Ana Ruiz" with the "Century" badge
            // When that user opens Ana's recognition
            // Then the call is refused with "PW_Error_Not_Found"
            // And no milestone or badge of Ana's is in the answer
        }
    );

    test.fixme(
        'Recognition for a volunteer with 200 awards stays inside its budget @card:REC-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:REC-002 @api @op:Recognition.getRecognition @bulk
            // Given a coordinator
            // And a volunteer "Ana Ruiz" with 100 Volunteer Milestones and 100 Volunteer Badges
            // When the coordinator opens Ana's recognition
            // Then the answer lists all 100 milestones and all 100 badges
            // And the call stays within 4 SOQL queries, 0 DML statements, and 300 ms of CPU
        }
    );

    test.fixme('Milestones and badges given in the last few days @card:REC-002', { tag: '@api' }, async () => {
        // Tags: @card:REC-002 @api @op:Recognition.listRecentAwards
        // Given a coordinator
        // And a volunteer "Ana Ruiz" who reached "100 Hours" 2 days ago and earned "Century" 2 days ago
        // And a volunteer "Ben Cole" who earned "First Shift" 10 days ago
        // When the coordinator lists the awards from the last 7 days
        // Then the answer has 2 RecentAwards, both for Ana: "100 Hours" and "Century", each awarded 2 days ago
        // And Ben's "First Shift" badge is not in the answer
        // And the "100 Hours" RecentAward has a certificate link only if a certificate was made
    });

    test.fixme('Recent awards is refused for zero days @card:REC-002', { tag: '@api' }, async () => {
        // Tags: @card:REC-002 @api @op:Recognition.listRecentAwards @negative
        // Given a coordinator
        // When the coordinator lists the awards from the last 0 days
        // Then the call is refused with "PW_Error_Validation"
    });

    test.fixme('Milestones reached in one year, for certificates @card:REC-002', { tag: '@api' }, async () => {
        // Tags: @card:REC-002 @api @op:Recognition.listReachedMilestones
        // Given a coordinator
        // And volunteers "Ana Ruiz" and "Ben Cole" who each reached "100 Hours" this year, Ana with a certificate and Ben without
        // And a volunteer "Dev Shah" who reached "100 Hours" last year
        // When the coordinator lists the milestones reached this year without a certificate
        //   """
        //   { "query": { "year": <this year>, "withoutCertificateOnly": true } }
        //   """
        // Then the answer has one ReachedMilestone, for Ben, with his Volunteer Milestone Id and no certificate
        // And the same call with withoutCertificateOnly false answers Ana and Ben, and Ana's has a certificate link
        // And Dev is in neither answer
        // And the call stays within 3 SOQL queries, 0 DML statements, and 800 ms of CPU
    });

    test.fixme(
        "The signed-in volunteer's milestones and badges (My Badges, My Dashboard) @card:REC-002",
        { tag: '@api' },
        async () => {
            // Tags: @card:REC-002 @api @op:Recognition.getMyRecognition @guest
            // Given a volunteer "Ana Ruiz" with Lifetime Hours 60, the "50 Hours" milestone, and the "Half Century" badge
            // And a volunteer "Ben Cole" with the "Century" badge
            // And Ana is signed in to the portal
            // When Ana opens her recognition in the portal
            //   """
            //   POST /services/apexrest/portwood/v1/recognition/getMyRecognition  { "session": "<Ana's session key>" }
            //   """
            // Then the answer is a RecognitionSummary with contactId Ana
            // And it lists the "50 Hours" milestone and the "Half Century" badge
            // And it shows nothing of Ben's
        }
    );

    test.fixme(
        'The opt-in leaderboard; volunteers who chose Hidden never appear @card:REC-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:REC-002 @api @op:Recognition.getLeaderboard @guest
            // Given Portwood Settings has Leaderboard On true
            //   """
            //   PW_Settings__mdt.Default.PW_Leaderboard_Enabled__c = true
            //   """
            // And these volunteers:
            //   | Name       | Hours This Year | Show on Leaderboard |
            //   | Ana Ruiz   | 40              | true                |
            //   | Ben Cole   | 75              | true                |
            //   | Cara Diaz  | 90              | false               |
            //   | Dev Shah   | 20              | true                |
            // And those columns are these Contact fields
            //   """
            //   Hours This Year = Contact.PW_Hours_This_Year__c
            //   Show on Leaderboard = Contact.PW_Leaderboard_Opt_In__c
            //   """
            // And Ana is signed in to the portal
            // When Ana asks for the leaderboard for this year
            // Then the answer has 3 entries, in this order: "Ben C." rank 1 with 75 hours, "Ana R." rank 2 with 40 hours, "Dev S." rank 3 with 20 hours
            // And Ana's entry has isMe true and the others have isMe false
            // And Cara does not appear, by name or by rank
            // And no entry carries a full last name, an email address, or a record Id
        }
    );

    test.fixme('The all-time leaderboard ranks by lifetime hours @card:REC-002', { tag: '@api' }, async () => {
        // Tags: @card:REC-002 @api @op:Recognition.getLeaderboard @guest
        // Given Portwood Settings has Leaderboard On true
        // And volunteers "Ana Ruiz" with Lifetime Hours 300 and "Ben Cole" with Lifetime Hours 500, both shown on the leaderboard
        // And Ana is signed in to the portal
        // When Ana asks for the all-time leaderboard
        // Then "Ben C." is rank 1 with 500 hours and "Ana R." is rank 2 with 300 hours
    });

    test.fixme('The leaderboard is refused when the org turned it off @card:REC-002', { tag: '@api' }, async () => {
        // Tags: @card:REC-002 @api @op:Recognition.getLeaderboard @guest @negative
        // Given Portwood Settings has Leaderboard On false
        // And Ana is signed in to the portal
        // When Ana asks for the leaderboard for this year
        // Then the call is refused with "PW_Error_Feature_Off" with status 400
    });

    test.fixme(
        'The signed-in volunteer chooses to be shown on or hidden from the leaderboard @card:REC-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:REC-002 @api @op:Recognition.setLeaderboardChoice @guest
            // Given a volunteer "Ana Ruiz" with Show on Leaderboard false
            // And Ana is signed in to the portal
            // When Ana chooses "Shown"
            // Then the answer is "Shown"
            // And Ana's Show on Leaderboard is true
            //   """
            //   Contact.PW_Leaderboard_Opt_In__c = true
            //   """
        }
    );

    test.fixme(
        "A volunteer cannot change someone else's leaderboard choice @card:REC-002",
        { tag: '@api' },
        async () => {
            // Tags: @card:REC-002 @api @op:Recognition.setLeaderboardChoice @guest @negative @security
            // Given volunteers "Ana Ruiz" and "Ben Cole", both with Show on Leaderboard true
            // And Ana is signed in to the portal
            // When Ana sends the choice "Hidden" with Ben's Contact Id added to the request body
            //   """
            //   { "session": "<Ana's session key>", "choice": "Hidden", "contactId": "{Ben Cole}" }
            //   """
            // Then the call is refused with status 400, because the body has a field the operation does not take
            // And Ben's Show on Leaderboard is still true
            // And Ana's Show on Leaderboard is still true
        }
    );

    test.fixme(
        'Recognition views refuses a missing, expired, or forged session @card:REC-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:REC-002 @api @op:Recognition.getMyRecognition @op:Recognition.getLeaderboard @op:Recognition.setLeaderboardChoice @guest @negative @security
            // Given a volunteer "Ana Ruiz" with Show on Leaderboard true
            // And Portwood Settings has Leaderboard On true
            // When each of these sessions calls getMyRecognition, getLeaderboard, and setLeaderboardChoice "Hidden":
            //   | session                                                    |
            //   | no session                                                 |
            //   | a blank session                                            |
            //   | an expired session for Ana                                 |
            //   | a revoked session for Ana                                  |
            //   | a forged session                                           |
            //   | a session for Ana without the self scope (a kiosk session) |
            // Then every call is refused with "PW_Error_Not_Authorized" with status 401
            // And no query runs after the session check
            // And Ana's Show on Leaderboard is still true
        }
    );
});
