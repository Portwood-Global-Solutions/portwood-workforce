# Acceptance scenarios for the Insights module (INS).
# Contract: score/contracts/insights.yaml. Cards: score/tasks/ins.yaml.
# Tags and step conventions: score/acceptance/README.md.

@module:ins
Feature: Console home, insights, and metric snapshots
  The Console home page lists what needs doing today. The Insights page shows tiles and trends
  read from nightly Metric Snapshots, answers ready-made questions, and exports the numbers as a
  CSV with counts and totals only. Small groups are hidden so nobody can be picked out.

  # ---------------------------------------------------------------------------
  # INS-001: Home part (PW_InsightsHomeService)
  # ---------------------------------------------------------------------------

  @card:INS-001 @api @op:Hours.listHoursForApproval @op:Insights.getHomeTodos @op:Intake.listReviewQueue @op:Swaps.listSwapsForApproval
  Scenario: What needs doing today, each with the wizard that does it
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And 3 Applications with Status "Submitted"
    And 4 Assignments with Status "Completed" and Hours Status "Pending"
    And a Shift "Monday Sort" that starts tomorrow with People Needed 10 and 2 Assignments with Status "Confirmed"
    And 2 Shift Swaps with Status "Claimed"
    And 1 Incident with Status "Open" that "Casey Coordinator" reported, and 1 that someone else reported
    When "Casey Coordinator" calls Insights.getHomeTodos
    Then the call succeeds and returns these HomeTodos, highest priority first:
      | kind                 | count |
      | ApplicationsToReview | 3     |
      | HoursToApprove       | 4     |
      | SwapsToApprove       | 2     |
      | ShiftsShort          | 1     |
      | IncidentsOpen        | 1     |
    And every HomeTodo has a labelKey and a route that starts with "#/"
    And the HoursToApprove count equals the number of rows Hours.listHoursForApproval returns for "Casey Coordinator"
    And the ApplicationsToReview count equals the number of rows Intake.listReviewQueue returns for "Casey Coordinator"
    And the SwapsToApprove count equals the number of rows Swaps.listSwapsForApproval returns for "Casey Coordinator"
    And no ChecksToReview line is returned, because "Casey Coordinator" cannot read Background Checks

  @card:INS-001 @api @op:Insights.getHomeTodos
  Scenario: Home to-dos leave out kinds with nothing to do
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And no Application, Time Entry, Shift Swap, or Incident is waiting
    When "Casey Coordinator" calls Insights.getHomeTodos
    Then the call succeeds and returns an empty list

  @card:INS-001 @api @op:Insights.getHomeTodos @negative @security
  Scenario: Home to-dos run in user mode
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Una Unlisted" with no Portwood permission set
    And 3 Applications with Status "Submitted"
    When "Una Unlisted" calls Insights.getHomeTodos
    Then the call returns no HomeTodo with a count above 0, or is refused

  @card:INS-001 @api @op:Insights.getHomeTodos @bulk
  Scenario: Home to-dos stay within budget with 200 waiting records of each kind
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And 200 Applications with Status "Submitted"
    And 200 Assignments with Status "Completed" and Hours Status "Pending"
    And 200 Shifts starting in the next 3 days that each need more people
    When "Casey Coordinator" calls Insights.getHomeTodos
    Then the call uses at most 9 SOQL queries, 0 DML statements, and 2000 ms of CPU
    And the ApplicationsToReview count is 200

  # ---------------------------------------------------------------------------
  # INS-002: Metrics part (PW_InsightsMetricsService)
  # ---------------------------------------------------------------------------

  @card:INS-002 @api @op:Insights.getInsights
  Scenario: Tiles and trends for the Insights page, read from snapshots for past days
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And these Metric Snapshots for Program "Food Bank" with Period "Month":
      | Metric (PW_Metric__c) | Period Start (PW_Period_Start__c) | Value (PW_Value__c) |
      | Active People         | first day of last month           | 40                  |
      | Active People         | first day of this month           | 52                  |
    When "Casey Coordinator" calls Insights.getInsights with:
      """json
      {
        "query": {
          "range": { "startDate": "{first day of last month}", "endDate": "{today}" },
          "programIds": ["{Program Food Bank}"],
          "metricKeys": ["Active People"],
          "granularity": "Month"
        }
      }
      """
    Then the call succeeds and returns one MetricTile with metricKey "Active People", value 52, previousValue 40, unit "Count", and suppressed false
    And the trend has 2 TrendPoints, 40 then 52
    And the snapshotDate is the date of the latest Metric Snapshot used

  @card:INS-002 @api @op:Insights.getInsights
  Scenario: Insights hide numbers drawn from too few people
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a Metric Snapshot "Active People" for Program "Food Bank" this month with Value 4
    When "Casey Coordinator" calls Insights.getInsights for this month, Program "Food Bank", and metric "Active People"
    Then the MetricTile "Active People" has suppressed true and shows no value
    And the suppressedCount is at least 1

  @card:INS-002 @api @op:Insights.getInsights @negative
  Scenario: Get insights is refused: We don't know that number. Pick one from the list
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    When "Casey Coordinator" calls Insights.getInsights with metricKeys ["Volunteer Shoe Size"] for this month
    Then the call is refused with "PW_Error_Ins_Unknown_Metric"

  @card:INS-002 @api @op:Insights.getInsights @negative
  Scenario: Get insights is refused: Pick a range of five years or less
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    When "Casey Coordinator" calls Insights.getInsights with a range from 6 years ago to today and metric "Hours"
    Then the call is refused with "PW_Error_Ins_Range_Too_Long"

  @card:INS-002 @api @op:Insights.getInsights @negative
  Scenario: Get insights is refused when the range ends before it starts
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    When "Casey Coordinator" calls Insights.getInsights with a range from today to 30 days ago and metric "Hours"
    Then the call is refused with "PW_Error_Validation"

  @card:INS-002 @api @op:Insights.getInsights @negative @security
  Scenario: Get insights runs in user mode
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Una Unlisted" with no Portwood permission set
    And a Metric Snapshot "Hours" for Program "Food Bank" this month with Value 300
    When "Una Unlisted" calls Insights.getInsights for this month and metric "Hours"
    Then the call returns no value from the "Food Bank" snapshot, or is refused

  @card:INS-002 @api @op:Insights.getInsights @bulk
  Scenario: Get insights stays within budget with 200 snapshots and 200 assignments
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And 200 Metric Snapshots across 8 metrics and 25 months for Program "Food Bank"
    And 200 Assignments with Status "Completed" today
    When "Casey Coordinator" calls Insights.getInsights for the last 24 months with all 8 metrics and granularity "Month"
    Then the call uses at most 9 SOQL queries, 0 DML statements, 4000 ms of CPU, and 40000 rows

  @card:INS-002 @api @op:Insights.exportInsightsCsv
  Scenario: The numbers behind the Insights page as CSV. Counts and totals only, never names
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with an Assignment with Status "Completed" in Program "Food Bank" this month
    And Metric Snapshots "Active People" and "Hours" for Program "Food Bank" this month with Values 52 and 310
    When "Casey Coordinator" calls Insights.exportInsightsCsv for this month, Program "Food Bank", and metrics "Active People" and "Hours"
    Then the call succeeds and returns a FileLink whose fileName ends in ".csv"
    And one ContentVersion is saved with that file
    And the CSV has a header row and rows for "Active People" with 52 and "Hours" with 310
    And the CSV contains no Contact name, email, or Id, and not the text "Ava Reed"

  @card:INS-002 @api @op:Insights.exportInsightsCsv @negative
  Scenario: Export insights is refused for an unknown metric
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    When "Casey Coordinator" calls Insights.exportInsightsCsv with metricKeys ["Volunteer Shoe Size"] for this month
    Then the call is refused with "PW_Error_Ins_Unknown_Metric"
    And no ContentVersion is saved

  @card:INS-002 @api @op:Insights.listQuestions
  Scenario: The Ask a question list
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    When "Casey Coordinator" calls Insights.listQuestions
    Then the call succeeds and returns at least one QuestionItem
    And every QuestionItem has a unique questionKey, a labelKey, at least one metricKey from the Metric Snapshot Metric values, and a defaultDays above 0

  @card:INS-002 @api @op:Insights.answerQuestion @op:Insights.listQuestions
  Scenario: Answer one question for a range and programs
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And Metric Snapshots "New People" for Program "Food Bank" for each of the last 3 months with Values 12, 15, and 20
    And "how-many-new-volunteers" is a questionKey that Insights.listQuestions returns with metric "New People"
    When "Casey Coordinator" calls Insights.answerQuestion with:
      """json
      {
        "questionKey": "{questionKey for New People}",
        "query": {
          "range": { "startDate": "{first day of the month 2 months ago}", "endDate": "{today}" },
          "programIds": ["{Program Food Bank}"],
          "metricKeys": [],
          "granularity": "Month"
        }
      }
      """
    Then the call succeeds and returns an AnswerResult with value 47, unit "Count", and suppressed false
    And the AnswerResult has 3 points, 12, 15, and 20

  @card:INS-002 @api @op:Insights.answerQuestion @negative
  Scenario: Answer question is refused for a question that is not on the list
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    When "Casey Coordinator" calls Insights.answerQuestion with questionKey "what-is-the-weather" for this month
    Then the call is refused with "PW_Error_Ins_Unknown_Question"

  @card:INS-002 @api @op:Insights.getLedTeamSummary @lead
  Scenario: The signed-in lead's fill rate and hours for the shifts they lead
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Leo Lead" with Lead Volunteer checked
    And "Leo Lead" is Lead Volunteer on 2 Shifts this month, each with People Needed 5
    And those Shifts have 8 Assignments with Status "Completed" totaling 24 Hours and 1 Assignment with Status "No Show"
    And a Shift "Rita's Shift" this month led by "Rita Other" with 5 Assignments with Status "Completed"
    And "Leo Lead" has a portal session with Sign-In Type "Lead"
    When "Leo Lead" posts to portwood/v1/insights/getLedTeamSummary with:
      """json
      { "range": { "startDate": "{first day of this month}", "endDate": "{last day of this month}" } }
      """
    Then the answer is HTTP 200 with a TeamSummary:
      | field            | value |
      | shiftsLed        | 2     |
      | fillRate         | 0.9   |
      | hoursThisMonth   | 24    |
      | noShowsThisMonth | 1     |
    And nothing from "Rita's Shift" is counted

  @card:INS-002 @api @op:Insights.getLedTeamSummary @lead @negative
  Scenario: Lead team summary is refused for a bad range
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Leo Lead" with Lead Volunteer checked
    And "Leo Lead" has a portal session with Sign-In Type "Lead"
    When "Leo Lead" posts to portwood/v1/insights/getLedTeamSummary with a range whose startDate is "not-a-date"
    Then the answer is HTTP 400 with label key "PW_Error_Validation"

  @card:INS-002 @api @op:Insights.getLedTeamSummary @lead @negative @security
  Scenario: Insights metrics refuses a missing, expired, or forged session
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Leo Lead" with Lead Volunteer checked
    And these cases, each tried on its own:
      | session                                                             |
      | no session                                                          |
      | a blank session                                                     |
      | a portal session with Sign-In Type "Lead" that expired 1 minute ago |
      | a portal session with Sign-In Type "Lead" that was revoked          |
      | a forged session key that matches no Portal Session                 |
      | a portal session with Sign-In Type "Magic Link" (no lead scope)     |
    And "Leo Lead" has the case's session
    When the portal posts to portwood/v1/insights/getLedTeamSummary with that session and this month's range
    Then the answer is HTTP 401 with label key "PW_Error_Not_Authorized"
    And no query ran in the Insights service

  # ---------------------------------------------------------------------------
  # INS-003: Snapshots part (PW_InsightsSnapshotsService, PW_MetricSnapshotJob)
  # ---------------------------------------------------------------------------

  @card:INS-003 @api @op:Insights.takeSnapshots @system
  Scenario: Nightly, write Metric Snapshot rows (date, metric, program, chapter, value) for one day
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a Chapter "North"
    And Program "Food Bank" has Chapter "North"
    And 3 volunteers each with an Assignment with Status "Completed" and Hours 2 on a Shift in Program "Food Bank" yesterday
    When the system calls Insights.takeSnapshots with snapshotDate yesterday
    Then the call returns a SnapshotResult with snapshotDate yesterday and rowsWritten above 0
    And a Metric Snapshot (PW_Metric_Snapshot__c) is saved with:
      | field                             | value       |
      | Metric (PW_Metric__c)             | Hours       |
      | Period (PW_Period_Type__c)        | Day         |
      | Period Start (PW_Period_Start__c) | yesterday   |
      | Program (PW_Program__c)           | Food Bank   |
      | Chapter (PW_Chapter__c)           | North       |
      | Value (PW_Value__c)               | 6           |
    And every Metric Snapshot written has a Snapshot Key (PW_Unique_Ref__c) made of the date, metric, program, and chapter

  @card:INS-003 @api @op:Insights.takeSnapshots @system
  Scenario: Taking the same day's snapshots twice does not double count
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And the system already called Insights.takeSnapshots with snapshotDate yesterday
    When the system calls Insights.takeSnapshots with snapshotDate yesterday again
    Then there is still exactly one Metric Snapshot per Snapshot Key for yesterday

  @card:INS-003 @api @op:Insights.rebuildSnapshots
  Scenario: Rebuild snapshots for a past range, after an import or a merge
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And Metric Snapshots "Hours" for Program "Food Bank" for each day of last week with Value 0
    And 5 Time Entries with Status "Approved" and Hours 4 in Program "Food Bank" dated last Tuesday were imported afterward
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    When "Andy Admin" calls Insights.rebuildSnapshots with a range from last Monday to last Sunday
    Then the call returns 7
    And after the queued work finishes, the "Hours" Metric Snapshot for Program "Food Bank" last Tuesday has Value 20

  @card:INS-003 @api @op:Insights.rebuildSnapshots @negative
  Scenario: Rebuild snapshots is refused for a range longer than five years
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    When "Andy Admin" calls Insights.rebuildSnapshots with a range from 6 years ago to today
    Then the call is refused with "PW_Error_Ins_Range_Too_Long"
    And no Metric Snapshot changes

  @card:INS-003 @api @op:Insights.rebuildSnapshots @negative @security
  Scenario: Only an admin can rebuild snapshots
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    When "Casey Coordinator" calls Insights.rebuildSnapshots for last week
    Then the call is refused with "PW_Error_Not_Authorized"
    And no snapshot job is queued

  @card:INS-003 @api @op:Insights.rebuildSnapshots @negative @security
  Scenario: Rebuild snapshots runs in user mode
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Una Unlisted" with no Portwood permission set
    When "Una Unlisted" calls Insights.rebuildSnapshots for last week
    Then the call is refused
    And no Metric Snapshot changes

  @card:INS-003 @api @op:Insights.takeSnapshots @system @bulk
  Scenario: The nightly snapshot job handles 200 records in one batch
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And 200 Assignments with Status "Completed" yesterday across 10 Programs
    When PW_MetricSnapshotJob runs one batch of 200 for yesterday
    Then the batch uses at most 12 SOQL queries, 2 DML statements, 9000 ms of CPU, and 45000 rows
    And the "Shifts Filled" Metric Snapshots for yesterday add up across the 10 Programs to the filled shifts in the data

  # ---------------------------------------------------------------------------
  # INS-004: Start your day on the Console home page (screen "home")
  # ---------------------------------------------------------------------------

  @card:INS-004 @api @ui @op:Insights.getHomeTodos
  Scenario: Home shows counts that match each queue
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And 3 Applications with Status "Submitted"
    And 4 Assignments with Status "Completed" and Hours Status "Pending"
    And "Casey Coordinator" is signed in to the Console
    When "Casey Coordinator" opens the Console at "#/"
    Then the home list shows "Applications to review" with 3 and "Hours to approve" with 4
    And each count equals the count on the screen it links to

  @card:INS-004 @ui @op:Insights.getHomeTodos
  Scenario: Each to-do opens its screen
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And 3 Applications with Status "Submitted"
    And "Casey Coordinator" is signed in to the Console
    When "Casey Coordinator" opens the Console at "#/" and clicks the blue button on "Applications to review"
    Then the Console shows the screen at the route the HomeTodo named
    And that screen lists the 3 Applications

  @card:INS-004 @ui @op:Insights.getHomeTodos
  Scenario: An empty list says you are all caught up
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And Insights.getHomeTodos returns an empty list
    When "Casey Coordinator" opens the Console at "#/"
    Then the home page says you are all caught up
    And no to-do rows are shown

  @card:INS-004 @ui @op:Insights.getHomeTodos @bulk @a11y
  Scenario: The home list stays usable with 200 to-dos
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And Insights.getHomeTodos returns 200 HomeTodos
    When "Casey Coordinator" opens the Console at "#/"
    Then the list is paged, sorted by priority, and every row is reachable by keyboard

  @card:INS-004 @ui @op:Insights.getHomeTodos @a11y
  Scenario: The home page works by keyboard only
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    When "Casey Coordinator" opens the Console at "#/" and uses only the keyboard
    Then every control is reachable with visible focus
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------
  # INS-005: Read your volunteer numbers (screen "insights")
  # ---------------------------------------------------------------------------

  @card:INS-005 @api @ui @op:Insights.answerQuestion @op:Insights.exportInsightsCsv @op:Insights.getInsights @op:Insights.listQuestions @op:Insights.rebuildSnapshots
  Scenario: A coordinator sees active volunteers for the last 12 months
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And Metric Snapshots "Active People" with Period "Month" for each of the last 12 months, each with Value 20 or more
    And "Casey Coordinator" is signed in to the Console
    When "Casey Coordinator" opens the Console at "#/insights" and picks "Active People" for the last 12 months
    Then the tile shows this month's "Active People" with last month's number beside it
    And the trend chart has 12 points that match the Metric Snapshot values
    And the chart has a text table of the same numbers for screen readers

  @card:INS-005 @api @ui @op:Insights.answerQuestion @op:Insights.exportInsightsCsv @op:Insights.getInsights @op:Insights.listQuestions @op:Insights.rebuildSnapshots
  Scenario: A ready-made question is answered with a number and a list
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And Metric Snapshots "New People" for each of the last 3 months with Values 12, 15, and 20
    And "Casey Coordinator" is signed in to the Console
    When "Casey Coordinator" opens the Console at "#/insights", opens Ask a question, and picks the question about new volunteers
    Then the answer shows the number 47
    And a list shows 12, 15, and 20 by month, with a link to the report behind it

  @card:INS-005 @api @ui @op:Insights.answerQuestion @op:Insights.exportInsightsCsv @op:Insights.getInsights @op:Insights.listQuestions @op:Insights.rebuildSnapshots
  Scenario: The CSV matches the chart
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And Metric Snapshots "Hours" for each of the last 6 months
    And "Casey Coordinator" is signed in to the Console
    When "Casey Coordinator" opens the Console at "#/insights", picks "Hours" for the last 6 months, and clicks Download CSV
    Then the downloaded CSV has one row per month with the same values the chart shows
    And the CSV has no names

  @card:INS-005 @api @ui @op:Insights.rebuildSnapshots
  Scenario: An admin rebuilds past days from the Insights page
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And "Andy Admin" is signed in to the Console
    When "Andy Admin" opens the Console at "#/insights", starts Rebuild past days, picks last week, and clicks the blue button on the review step
    Then the page says 7 days will be rebuilt
    And Insights.rebuildSnapshots was called with last week's range
    And when "Casey Coordinator" opens "#/insights", Rebuild past days is not shown

  @card:INS-005 @ui @op:Insights.answerQuestion @op:Insights.getInsights @op:Insights.rebuildSnapshots @negative
  Scenario: The Insights page shows refusals in plain words
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And these cases, each tried on its own:
      | operation         | labelKey                      | message                                                  |
      | getInsights       | PW_Error_Validation           | Something needs a fix. Check the answers marked in red.  |
      | getInsights       | PW_Error_Ins_Unknown_Metric   | We don't know that number. Pick one from the list.       |
      | rebuildSnapshots  | PW_Error_Ins_Range_Too_Long   | Pick a range of five years or less.                      |
      | answerQuestion    | PW_Error_Ins_Unknown_Question | We don't know that question. Pick one from the list.     |
    And Insights.the case's operation is set to fail with the case's labelKey
    When "Casey Coordinator" opens the Console at "#/insights" and runs the step that calls the case's operation
    Then the step shows the case's message

  @card:INS-005 @ui @op:Insights.listQuestions @bulk @a11y
  Scenario: The question list stays usable with 200 questions
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And Insights.listQuestions returns 200 QuestionItems
    When "Casey Coordinator" opens Ask a question on "#/insights"
    Then the list is paged, sorted, and every row is reachable by keyboard

  @card:INS-005 @ui @op:Insights.answerQuestion @op:Insights.exportInsightsCsv @op:Insights.getInsights @op:Insights.listQuestions @op:Insights.rebuildSnapshots @a11y
  Scenario: The Insights page works by keyboard only
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    When "Casey Coordinator" opens the Console at "#/insights" and uses only the keyboard
    Then every control is reachable with visible focus
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------
  # INS-006: Watch volunteer engagement on a dashboard (reports)
  # ---------------------------------------------------------------------------

  @card:INS-006 @api @ui
  Scenario: Active volunteers by month comes from snapshots
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And Metric Snapshots "Active People" with Period "Month" for each of the last 6 months with Values 30, 32, 35, 33, 40, and 41
    And "Casey Coordinator" is signed in to Salesforce
    When "Casey Coordinator" runs the Portwood report of active volunteers by month
    Then the report shows 6 months with the values 30, 32, 35, 33, 40, and 41
    And the report's source is the Metric Snapshot report type

  @card:INS-006 @api @ui
  Scenario: New versus lapsed shows by quarter
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And Metric Snapshots "New People" and "Lapsed People" with Period "Month" for each month of the last 2 quarters
    When "Casey Coordinator" runs the Portwood report of new versus lapsed volunteers
    Then the report groups by quarter and shows the "New People" and "Lapsed People" totals side by side
    And each quarter's totals equal the sum of its months' Metric Snapshot values

  @card:INS-006 @api @ui
  Scenario: The dashboard runs as the viewing user
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a Chapter "North" and a Chapter "South"
    And Metric Snapshots "Active People" for both Chapters this month
    And a staff user "Nora North" with the "Portwood Chapter Coordinator" permission set group who sees only Chapter "North"
    When "Nora North" opens the Portwood Engagement dashboard
    Then the dashboard runs as "Nora North" and shows only Chapter "North" numbers
    And each dashboard component shows the same number as the report behind it

  @card:INS-006 @ui @security
  Scenario: Users without Portwood permission sets cannot open the engagement folders
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Una Unlisted" with no Portwood permission set
    When "Una Unlisted" opens Reports and Dashboards
    Then the Portwood engagement report folder and dashboard folder are not listed

  @card:INS-006 @api @bulk
  Scenario: Engagement reports run within report limits on 2,000 snapshots
    Given the default Portwood Settings
    And the Portwood Settings Small Group Size is 10
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And 2000 Metric Snapshots across every Metric value
    When "Casey Coordinator" runs each Portwood engagement report
    Then each report finishes inside the standard report limits with no error
    And every report and dashboard name and folder name starts with "PW_" in its API name

  @card:INS-008 @api @op:Insights.getFeatureSwitches
  Scenario: Any Console user reads which parts are on
    Given Portwood Settings with Chapters On checked and Kiosk On unchecked
    And a staff user "Erin Events" with the "Portwood Event Staff" permission set group
    When "Erin Events" calls Insights.getFeatureSwitches
    Then the answer has chapters enabled and kiosk not enabled
    And it holds no other setting
