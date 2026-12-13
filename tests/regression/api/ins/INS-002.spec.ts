// Regression script for INS-002 (API, through the Apex REST resources): Insights service: metrics.
// Skeleton written by tools/generators/regression from the @card:INS-002 scenarios in
// score/acceptance/ins.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('INS-002 Insights service: metrics', () => {
    test.fixme(
        'Tiles and trends for the Insights page, read from snapshots for past days @card:INS-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:INS-002 @api @op:Insights.getInsights
            // Given the default Portwood Settings
            // And the Portwood Settings Small Group Size is 10
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And these Metric Snapshots for Program "Food Bank" with Period "Month":
            //   | Metric (PW_Metric__c) | Period Start (PW_Period_Start__c) | Value (PW_Value__c) |
            //   | Active People         | first day of last month           | 40                  |
            //   | Active People         | first day of this month           | 52                  |
            // When "Casey Coordinator" calls Insights.getInsights with:
            //   """json
            //   {
            //     "query": {
            //       "range": { "startDate": "{first day of last month}", "endDate": "{today}" },
            //       "programIds": ["{Program Food Bank}"],
            //       "metricKeys": ["Active People"],
            //       "granularity": "Month"
            //     }
            //   }
            //   """
            // Then the call succeeds and returns one MetricTile with metricKey "Active People", value 52, previousValue 40, unit "Count", and suppressed false
            // And the trend has 2 TrendPoints, 40 then 52
            // And the snapshotDate is the date of the latest Metric Snapshot used
        }
    );

    test.fixme('Insights hide numbers drawn from too few people @card:INS-002', { tag: '@api' }, async () => {
        // Tags: @card:INS-002 @api @op:Insights.getInsights
        // Given the default Portwood Settings
        // And the Portwood Settings Small Group Size is 10
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a Metric Snapshot "Active People" for Program "Food Bank" this month with Value 4
        // When "Casey Coordinator" calls Insights.getInsights for this month, Program "Food Bank", and metric "Active People"
        // Then the MetricTile "Active People" has suppressed true and shows no value
        // And the suppressedCount is at least 1
    });

    test.fixme(
        "Get insights is refused: We don't know that number. Pick one from the list @card:INS-002",
        { tag: '@api' },
        async () => {
            // Tags: @card:INS-002 @api @op:Insights.getInsights @negative
            // Given the default Portwood Settings
            // And the Portwood Settings Small Group Size is 10
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // When "Casey Coordinator" calls Insights.getInsights with metricKeys ["Volunteer Shoe Size"] for this month
            // Then the call is refused with "PW_Error_Ins_Unknown_Metric"
        }
    );

    test.fixme(
        'Get insights is refused: Pick a range of five years or less @card:INS-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:INS-002 @api @op:Insights.getInsights @negative
            // Given the default Portwood Settings
            // And the Portwood Settings Small Group Size is 10
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // When "Casey Coordinator" calls Insights.getInsights with a range from 6 years ago to today and metric "Hours"
            // Then the call is refused with "PW_Error_Ins_Range_Too_Long"
        }
    );

    test.fixme(
        'Get insights is refused when the range ends before it starts @card:INS-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:INS-002 @api @op:Insights.getInsights @negative
            // Given the default Portwood Settings
            // And the Portwood Settings Small Group Size is 10
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // When "Casey Coordinator" calls Insights.getInsights with a range from today to 30 days ago and metric "Hours"
            // Then the call is refused with "PW_Error_Validation"
        }
    );

    test.fixme('Get insights runs in user mode @card:INS-002', { tag: '@api' }, async () => {
        // Tags: @card:INS-002 @api @op:Insights.getInsights @negative @security
        // Given the default Portwood Settings
        // And the Portwood Settings Small Group Size is 10
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Una Unlisted" with no Portwood permission set
        // And a Metric Snapshot "Hours" for Program "Food Bank" this month with Value 300
        // When "Una Unlisted" calls Insights.getInsights for this month and metric "Hours"
        // Then the call returns no value from the "Food Bank" snapshot, or is refused
    });

    test.fixme(
        'Get insights stays within budget with 200 snapshots and 200 assignments @card:INS-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:INS-002 @api @op:Insights.getInsights @bulk
            // Given the default Portwood Settings
            // And the Portwood Settings Small Group Size is 10
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And 200 Metric Snapshots across 8 metrics and 25 months for Program "Food Bank"
            // And 200 Assignments with Status "Completed" today
            // When "Casey Coordinator" calls Insights.getInsights for the last 24 months with all 8 metrics and granularity "Month"
            // Then the call uses at most 8 SOQL queries, 0 DML statements, 4000 ms of CPU, and 40000 rows
        }
    );

    test.fixme(
        'The numbers behind the Insights page as CSV. Counts and totals only, never names @card:INS-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:INS-002 @api @op:Insights.exportInsightsCsv
            // Given the default Portwood Settings
            // And the Portwood Settings Small Group Size is 10
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed" with an Assignment with Status "Completed" in Program "Food Bank" this month
            // And Metric Snapshots "Active People" and "Hours" for Program "Food Bank" this month with Values 52 and 310
            // When "Casey Coordinator" calls Insights.exportInsightsCsv for this month, Program "Food Bank", and metrics "Active People" and "Hours"
            // Then the call succeeds and returns a FileLink whose fileName ends in ".csv"
            // And one ContentVersion is saved with that file
            // And the CSV has a header row and rows for "Active People" with 52 and "Hours" with 310
            // And the CSV contains no Contact name, email, or Id, and not the text "Ava Reed"
        }
    );

    test.fixme('Export insights is refused for an unknown metric @card:INS-002', { tag: '@api' }, async () => {
        // Tags: @card:INS-002 @api @op:Insights.exportInsightsCsv @negative
        // Given the default Portwood Settings
        // And the Portwood Settings Small Group Size is 10
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // When "Casey Coordinator" calls Insights.exportInsightsCsv with metricKeys ["Volunteer Shoe Size"] for this month
        // Then the call is refused with "PW_Error_Ins_Unknown_Metric"
        // And no ContentVersion is saved
    });

    test.fixme('The Ask a question list @card:INS-002', { tag: '@api' }, async () => {
        // Tags: @card:INS-002 @api @op:Insights.listQuestions
        // Given the default Portwood Settings
        // And the Portwood Settings Small Group Size is 10
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // When "Casey Coordinator" calls Insights.listQuestions
        // Then the call succeeds and returns at least one QuestionItem
        // And every QuestionItem has a unique questionKey, a labelKey, at least one metricKey from the Metric Snapshot Metric values, and a defaultDays above 0
    });

    test.fixme('Answer one question for a range and programs @card:INS-002', { tag: '@api' }, async () => {
        // Tags: @card:INS-002 @api @op:Insights.answerQuestion @op:Insights.listQuestions
        // Given the default Portwood Settings
        // And the Portwood Settings Small Group Size is 10
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And Metric Snapshots "New People" for Program "Food Bank" for each of the last 3 months with Values 12, 15, and 20
        // And "how-many-new-volunteers" is a questionKey that Insights.listQuestions returns with metric "New People"
        // When "Casey Coordinator" calls Insights.answerQuestion with:
        //   """json
        //   {
        //     "questionKey": "{questionKey for New People}",
        //     "query": {
        //       "range": { "startDate": "{first day of the month 2 months ago}", "endDate": "{today}" },
        //       "programIds": ["{Program Food Bank}"],
        //       "metricKeys": [],
        //       "granularity": "Month"
        //     }
        //   }
        //   """
        // Then the call succeeds and returns an AnswerResult with value 47, unit "Count", and suppressed false
        // And the AnswerResult has 3 points, 12, 15, and 20
    });

    test.fixme(
        'Answer question is refused for a question that is not on the list @card:INS-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:INS-002 @api @op:Insights.answerQuestion @negative
            // Given the default Portwood Settings
            // And the Portwood Settings Small Group Size is 10
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // When "Casey Coordinator" calls Insights.answerQuestion with questionKey "what-is-the-weather" for this month
            // Then the call is refused with "PW_Error_Ins_Unknown_Question"
        }
    );

    test.fixme(
        "The signed-in lead's fill rate and hours for the shifts they lead @card:INS-002",
        { tag: '@api' },
        async () => {
            // Tags: @card:INS-002 @api @op:Insights.getLedTeamSummary @lead
            // Given the default Portwood Settings
            // And the Portwood Settings Small Group Size is 10
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Leo Lead" with Lead Volunteer checked
            // And "Leo Lead" is Lead Volunteer on 2 Shifts this month, each with People Needed 5
            // And those Shifts have 8 Assignments with Status "Completed" totaling 24 Hours and 1 Assignment with Status "No Show"
            // And a Shift "Rita's Shift" this month led by "Rita Other" with 5 Assignments with Status "Completed"
            // And "Leo Lead" has a portal session with Sign-In Type "Lead"
            // When "Leo Lead" posts to portwood/v1/insights/getLedTeamSummary with:
            //   """json
            //   { "range": { "startDate": "{first day of this month}", "endDate": "{last day of this month}" } }
            //   """
            // Then the answer is HTTP 200 with a TeamSummary:
            //   | field            | value |
            //   | shiftsLed        | 2     |
            //   | fillRate         | 0.9   |
            //   | hoursThisMonth   | 24    |
            //   | noShowsThisMonth | 1     |
            // And nothing from "Rita's Shift" is counted
        }
    );

    test.fixme('Lead team summary is refused for a bad range @card:INS-002', { tag: '@api' }, async () => {
        // Tags: @card:INS-002 @api @op:Insights.getLedTeamSummary @lead @negative
        // Given the default Portwood Settings
        // And the Portwood Settings Small Group Size is 10
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Leo Lead" with Lead Volunteer checked
        // And "Leo Lead" has a portal session with Sign-In Type "Lead"
        // When "Leo Lead" posts to portwood/v1/insights/getLedTeamSummary with a range whose startDate is "not-a-date"
        // Then the answer is HTTP 400 with label key "PW_Error_Validation"
    });

    test.fixme(
        'Insights metrics refuses a missing, expired, or forged session @card:INS-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:INS-002 @api @op:Insights.getLedTeamSummary @lead @negative @security
            // Given the default Portwood Settings
            // And the Portwood Settings Small Group Size is 10
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Leo Lead" with Lead Volunteer checked
            // And these cases, each tried on its own:
            //   | session                                                             |
            //   | no session                                                          |
            //   | a blank session                                                     |
            //   | a portal session with Sign-In Type "Lead" that expired 1 minute ago |
            //   | a portal session with Sign-In Type "Lead" that was revoked          |
            //   | a forged session key that matches no Portal Session                 |
            //   | a portal session with Sign-In Type "Magic Link" (no lead scope)     |
            // And "Leo Lead" has the case's session
            // When the portal posts to portwood/v1/insights/getLedTeamSummary with that session and this month's range
            // Then the answer is HTTP 401 with label key "PW_Error_Not_Authorized"
            // And no query ran in the Insights service
        }
    );
});
