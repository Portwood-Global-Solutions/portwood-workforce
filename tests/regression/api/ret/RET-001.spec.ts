// Regression script for RET-001 (API, through the Apex REST resources): Retention service: scores.
// Skeleton written by tools/generators/regression from the @card:RET-001 scenarios in
// score/acceptance/ret.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('RET-001 Retention service: scores', () => {
    test.fixme('Volunteers likely to lapse, with suggested nudges @card:RET-001', { tag: '@api' }, async () => {
        // Tags: @card:RET-001 @api @op:Retention.listAtRiskVolunteers
        // Given a coordinator
        // And a program "Food Rescue"
        // And these volunteers in "Food Rescue":
        //   | Name      | Lapse Risk | Reliability Score | Last Shift Date | No-Shows |
        //   | Ana Ruiz  | High       | 55                | 95 days ago     | 3        |
        //   | Ben Cole  | Medium     | 80                | 50 days ago     | 1        |
        //   | Cara Diaz | Low        | 98                | 6 days ago      | 0        |
        // And those columns are these Contact fields
        //   """
        //   Lapse Risk = Contact.PW_Lapse_Risk__c
        //   Reliability Score = Contact.PW_Reliability_Score__c
        //   Last Shift Date = Contact.PW_Last_Shift_Date__c
        //   No-Shows = Contact.PW_No_Show_Count__c
        //   A volunteer is "in" a program when they have an Assignment on a Shift of one of its Roles
        //   """
        // When the coordinator lists at-risk volunteers with minimum risk "Medium" for "Food Rescue", at most 50
        //   """
        //   { "filter": { "minimumRisk": "Medium", "programIds": ["{Food Rescue}"], "limitCount": 50 } }
        //   """
        // Then the answer has 2 VolunteerRisks, Ana first and then Ben
        // And Ana's entry has reliabilityScore 55, lapseRisk "High", lastServedOn 95 days ago, noShows 3, and a suggestedNudgeKey
        // And Cara is not in the answer
    });

    test.fixme('At-risk list is refused when the limit is zero @card:RET-001', { tag: '@api' }, async () => {
        // Tags: @card:RET-001 @api @op:Retention.listAtRiskVolunteers @negative
        // Given a coordinator
        // When the coordinator lists at-risk volunteers with minimum risk "High" and a limit of 0
        //   """
        //   { "filter": { "minimumRisk": "High", "programIds": [], "limitCount": 0 } }
        //   """
        // Then the call is refused with "PW_Error_Validation"
    });

    test.fixme(
        'At-risk list shows nothing to a user without a Portwood permission set @card:RET-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:RET-001 @api @op:Retention.listAtRiskVolunteers @negative @security
            // Given a user with no Portwood permission set
            //   """
            //   None of PW_Admin, PW_Coordinator, PW_Chapter_Coordinator
            //   """
            // And a volunteer "Ana Ruiz" with Lapse Risk "High"
            // When that user lists at-risk volunteers with minimum risk "Low", at most 50
            // Then the answer has no VolunteerRisks, or the call is refused
            // And Ana's name is not in the answer
            // And no Contact is changed
        }
    );

    test.fixme(
        'Weekly, compute reliability and lapse risk from attendance, cancellations, and recency @card:RET-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:RET-001 @api @op:Retention.scoreVolunteers @system
            // Given Portwood Settings has Days Until Lapsed 120
            //   """
            //   PW_Settings__mdt.Default.PW_Lapse_Days__c = 120
            //   """
            // And a volunteer "Ana Ruiz" with 10 Assignments in the last year, all with Status "Completed", the last one 7 days ago
            // And a volunteer "Ben Cole" with 6 Assignments in the last year: 2 "Completed", 3 "No Show", and 1 "Cancelled" the day before its shift, the last one 130 days ago
            //   """
            //   Assignment = PW_Assignment__c (PW_Status__c, PW_Cancelled_On__c); Shift = PW_Shift__c (PW_Start__c)
            //   """
            // When the system scores Ana and Ben
            // Then Ana's Reliability Score is 100 and her Lapse Risk is "Low"
            // And Ben's Reliability Score is lower than Ana's and his Lapse Risk is "High"
            //   """
            //   Contact.PW_Reliability_Score__c (0 to 100), Contact.PW_Lapse_Risk__c
            //   """
            // And the answer is 2, the number of volunteers scored
        }
    );

    test.fixme('Scoring is refused for more than 200 people @card:RET-001', { tag: '@api' }, async () => {
        // Tags: @card:RET-001 @api @op:Retention.scoreVolunteers @system @negative
        // Given 201 volunteers
        // When the system scores all 201 volunteers in one call
        // Then the call is refused with "PW_Error_Too_Many"
        // And no Contact's Reliability Score or Lapse Risk changes
    });

    test.fixme('Score 200 volunteers in one call @card:RET-001', { tag: '@api' }, async () => {
        // Tags: @card:RET-001 @api @op:Retention.scoreVolunteers @system @bulk
        // Given 200 volunteers, each with 5 completed Assignments and 1 no-show in the last year
        // When the system scores all 200 volunteers in one call
        // Then each of the 200 volunteers has a Reliability Score and a Lapse Risk
        // And the answer is 200
        // And the call stays within 3 SOQL queries, 1 DML statement, 6000 ms of CPU, and 40000 rows
    });

    test.fixme('The weekly scoring job scores 200 volunteers in one batch @card:RET-001', { tag: '@api' }, async () => {
        // Tags: @card:RET-001 @api @op:Retention.scoreVolunteers @system @bulk
        // Given 200 volunteers with Assignments in the last year and no Reliability Score yet
        //   """
        //   Job = PW_RetentionScoringJob (weekly Sunday 04:00, batch size 200), registered in the job catalog
        //   """
        // When PW_RetentionScoringJob runs one batch of 200 volunteers
        // Then each of the 200 volunteers has a Reliability Score and a Lapse Risk
        // And the batch stays within the budget of Retention.scoreVolunteers: 3 SOQL queries, 1 DML statement, and 6000 ms of CPU
    });

    test.fixme(
        'Nightly, move volunteers between Active and Inactive by time since they last served @card:RET-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:RET-001 @api @op:Retention.runLifecycle @system
            // Given Portwood Settings has Days Until Lapsed 120
            // And these volunteers:
            //   | Name      | Volunteer Status | Last Shift Date |
            //   | Ana Ruiz  | Active           | 121 days ago    |
            //   | Ben Cole  | Active           | 30 days ago     |
            //   | Cara Diaz | Inactive         | 2 days ago      |
            //   | Dev Shah  | Do Not Place     | 300 days ago    |
            // And those columns are these Contact fields
            //   """
            //   Volunteer Status = Contact.PW_Volunteer_Status__c
            //   Last Shift Date = Contact.PW_Last_Shift_Date__c
            //   """
            // When the system runs the lifecycle pass as of today
            // Then Ana's Volunteer Status is "Inactive"
            // And Ben's Volunteer Status is still "Active"
            // And Cara's Volunteer Status is "Active"
            // And Dev's Volunteer Status is still "Do Not Place"
            // And the answer is a LifecycleResult with inactivated 1 and reactivated 1
        }
    );

    test.fixme(
        'The nightly lifecycle job moves 200 lapsed volunteers in one batch @card:RET-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:RET-001 @api @op:Retention.runLifecycle @system @bulk
            // Given Portwood Settings has Days Until Lapsed 120
            // And 200 volunteers with Volunteer Status "Active" and Last Shift Date 200 days ago
            //   """
            //   Job = PW_LifecycleJob (nightly 04:30, batch size 200), registered in the job catalog
            //   """
            // When PW_LifecycleJob runs one batch of 200 volunteers
            // Then each of the 200 volunteers has Volunteer Status "Inactive"
            // And the batch stays within the budget of Retention.runLifecycle: 2 SOQL queries, 1 DML statement, and 6000 ms of CPU
        }
    );

    test.fixme('Send a personal nudge or a template to lapsed volunteers @card:RET-001', { tag: '@api' }, async () => {
        // Tags: @card:RET-001 @api @op:Retention.sendNudges
        // Given a coordinator
        // And volunteers "Ana Ruiz" and "Ben Cole", both with Lapse Risk "High", an email address, and News Email Opt-In true
        // When the coordinator sends Ana and Ben the "We miss you" nudge with the personal note "We have new Saturday shifts. Hope to see you!"
        //   """
        //   { "request": { "contactIds": ["{Ana Ruiz}", "{Ben Cole}"], "templateKey": "PW_We_Miss_You", "personalNote": "We have new Saturday shifts. Hope to see you!" } }
        //   """
        // Then a "We miss you" email (PW_We_Miss_You) is queued for Ana and for Ben, each carrying the personal note
        // And the answer has 2 RecordResults, both with success true
    });

    test.fixme('A nudge skips a person who does not allow messages @card:RET-001', { tag: '@api' }, async () => {
        // Tags: @card:RET-001 @api @op:Retention.sendNudges @negative
        // Given a coordinator
        // And a volunteer "Ana Ruiz" who allows messages
        // And a volunteer "Ben Cole" who opted out of email
        // When the coordinator sends Ana and Ben the "We miss you" nudge
        // Then a "We miss you" email (PW_We_Miss_You) is queued for Ana
        // And no email is queued for Ben
        // And the answer has 2 RecordResults: Ana's with success true, and Ben's with success false
    });

    test.fixme('Send nudges is refused when nobody can get email @card:RET-001', { tag: '@api' }, async () => {
        // Tags: @card:RET-001 @api @op:Retention.sendNudges @negative
        // Given a coordinator
        // And a volunteer "Ana Ruiz" with no email address
        // And a volunteer "Ben Cole" who opted out of email
        // When the coordinator sends Ana and Ben the "We miss you" nudge
        // Then the call is refused with "PW_Error_Msg_No_Recipients"
        // And no email is queued
    });

    test.fixme('Send nudges is refused for more than 200 people @card:RET-001', { tag: '@api' }, async () => {
        // Tags: @card:RET-001 @api @op:Retention.sendNudges @negative
        // Given a coordinator
        // And 201 volunteers
        // When the coordinator sends all 201 volunteers the "We miss you" nudge in one call
        // Then the call is refused with "PW_Error_Too_Many"
        // And no email is queued
    });

    test.fixme(
        'Flag volunteers who also give, from Portwood gifts or, when present, NPSP or Nonprofit Cloud gifts read dynamically @card:RET-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:RET-001 @api @op:Retention.refreshDonorFlags @system
            // Given an org without NPSP or Nonprofit Cloud
            // And a volunteer "Ana Ruiz" with a Gift of 50 dollars, Status "Received", dated 40 days ago
            //   """
            //   Gift = PW_Gift__c (PW_Contact__c, PW_Amount__c = 50, PW_Status__c = Received, PW_Gift_Date__c = today - 40 days)
            //   """
            // And a volunteer "Ben Cole" with no gifts
            // When the system refreshes donor flags for Ana and Ben
            // Then Ana's Is Donor is true and Ben's Is Donor is false
            //   """
            //   Contact.PW_Is_Donor__c
            //   """
            // And the answer has a DonorFlag for Ana with donor true, source "Portwood", and lastGiftDate 40 days ago
            // And the answer has a DonorFlag for Ben with donor false and source "None"
            // And no query names an NPSP or Nonprofit Cloud object, because neither is installed
        }
    );

    test.fixme('Gifts recorded in NPSP flag a volunteer as a donor @card:RET-001', { tag: '@api' }, async () => {
        // Tags: @card:RET-001 @api @op:Retention.refreshDonorFlags @system @rehearsal
        // Given an org where NPSP is installed beside Portwood (the nightly rehearsal's NPSP org)
        // And a volunteer "Ana Ruiz" with a closed-won NPSP donation of 25 dollars dated 10 days ago and no Portwood Gift
        // When the system refreshes donor flags for Ana
        // Then Ana's Is Donor is true
        // And the answer has a DonorFlag for Ana with donor true, source "NPSP", and lastGiftDate 10 days ago
        // And Portwood names no NPSP type in its code; the gift is found through a describe-guarded dynamic query
    });

    test.fixme('Donor flags are refused for more than 200 people @card:RET-001', { tag: '@api' }, async () => {
        // Tags: @card:RET-001 @api @op:Retention.refreshDonorFlags @system @negative
        // Given 201 volunteers
        // When the system refreshes donor flags for all 201 volunteers in one call
        // Then the call is refused with "PW_Error_Too_Many"
        // And no Contact's Is Donor changes
    });

    test.fixme('Refresh donor flags for 200 volunteers in one call @card:RET-001', { tag: '@api' }, async () => {
        // Tags: @card:RET-001 @api @op:Retention.refreshDonorFlags @system @bulk
        // Given 200 volunteers, half of them with a received Gift in the last year
        // When the system refreshes donor flags for all 200 volunteers in one call
        // Then the 100 givers have Is Donor true and the other 100 have Is Donor false
        // And the answer has 200 DonorFlags
        // And the call stays within 4 SOQL queries, 1 DML statement, and 4000 ms of CPU
    });

    test.fixme(
        'The weekly donor flag job flags 200 volunteers in one batch @card:RET-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:RET-001 @api @op:Retention.refreshDonorFlags @system @bulk
            // Given 200 volunteers, each with a received Gift last month
            //   """
            //   Job = PW_DonorFlagJob (weekly Sunday 05:00, batch size 200), registered in the job catalog
            //   """
            // When PW_DonorFlagJob runs one batch of 200 volunteers
            // Then each of the 200 volunteers has Is Donor true
            // And the batch stays within the budget of Retention.refreshDonorFlags: 4 SOQL queries, 1 DML statement, and 4000 ms of CPU
        }
    );
});
