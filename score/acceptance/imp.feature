@module:imp
Feature: Impact
  The outcomes an org counts, such as meals served or trees planted, logged for a shift, an event,
  or a program; the value of volunteer time at the org's hourly rate; the funder impact report;
  the hours export many grants ask for; and the printed report. Groups smaller than the org's
  Small Group Size are hidden in the report so no one can be picked out.

  # ---------------------------------------------------------------------------
  # IMP-001: outcomes
  # ---------------------------------------------------------------------------

  @card:IMP-001 @api @op:Impact.saveMetric
  Scenario: Save an outcome the org counts
    Given a coordinator
    And no Impact Metric named "Meals Served"
    And a Program "Food Pantry"
    When the coordinator saves a metric with name "Meals Served", unit "meals", program "Food Pantry", show on portal true, and active true
    Then an Impact Metric "Meals Served" exists with Unit "meals", Program "Food Pantry", Show on Portal true, and Active true
      """
      Impact Metric = PW_Impact_Metric__c (Name, PW_Unit__c, PW_Active__c, PW_Program__c, PW_Show_On_Portal__c, PW_Description__c)
      """
    And the answer has its metricId, name "Meals Served", unit "meals", programName "Food Pantry", active true, entryCount 0, and totalThisYear 0
    And the call stays within 3 SOQL queries and 1 DML statement

  @card:IMP-001 @api @op:Impact.saveMetric @negative
  Scenario: A metric with no name is refused
    Given a coordinator
    When the coordinator saves a metric with name "" and unit "meals"
    Then the call is refused with "PW_Error_Validation"
    And no Impact Metric is created

  @card:IMP-001 @api @op:Impact.saveMetric @negative @security
  Scenario: A user without a Portwood permission set cannot save a metric
    Given a user with no Portwood permission set
    And an Impact Metric "Meals Served" with Unit "meals"
    When that user saves the metric with unit "plates"
    Then the call is refused with "PW_Error_Not_Authorized" before the service runs
    And the metric's Unit is still "meals"

  @card:IMP-001 @api @op:Impact.listMetrics
  Scenario: The org's outcomes with totals this year
    Given Portwood Settings has Year Starts In Month 1
    And an active Impact Metric "Meals Served" with Impact Entries of 120 and 80 dated this year and 50 dated last year
      """
      Impact Entry = PW_Impact_Entry__c (PW_Impact_Metric__c, PW_Amount__c, PW_Date__c, PW_Shift__c, PW_Event__c)
      """
    And a retired Impact Metric "Pounds Sorted" (Active false) with an entry of 300 dated this year
    And a coordinator
    When the coordinator opens the list of metrics
    Then the answer lists "Meals Served" with totalThisYear 200, entryCount 3, and active true
    And it lists "Pounds Sorted" with totalThisYear 300, entryCount 1, and active false
    And the call stays within 2 SOQL queries and 0 DML statements

  @card:IMP-001 @api @op:Impact.logImpact
  Scenario: Staff log outcomes
    Given a coordinator
    And an active Impact Metric "Meals Served"
    And a Shift "Saturday Meal Pack" that ended yesterday and an Event "Spring Food Drive"
    When the coordinator logs 120 "Meals Served" for the shift and 45 for the event, both dated yesterday
    Then the answer has 2 results, both with success true and a recordId
    And an Impact Entry exists with Metric "Meals Served", Amount 120, Date yesterday, Shift "Saturday Meal Pack", and the shift's Program
      """
      Impact Entry = PW_Impact_Entry__c (PW_Impact_Metric__c, PW_Amount__c, PW_Date__c, PW_Shift__c, PW_Event__c, PW_Program__c)
      """
    And an Impact Entry exists with Metric "Meals Served", Amount 45, Date yesterday, Event "Spring Food Drive", and the event's Program
    And the call stays within 4 SOQL queries and 1 DML statement

  @card:IMP-001 @api @op:Impact.logImpact @negative
  Scenario: Log impact is refused: That outcome is turned off. Pick another or turn it back on
    Given a coordinator
    And a retired Impact Metric "Pounds Sorted" (Active false)
    When the coordinator logs 300 "Pounds Sorted" for yesterday
    Then the result has success false and errorKey "PW_Error_Imp_Metric_Inactive"
    And no Impact Entry is created for "Pounds Sorted"

  @card:IMP-001 @api @op:Impact.logImpact @negative
  Scenario: Log impact is refused: Enter a number zero or more
    Given a coordinator
    And an active Impact Metric "Meals Served"
    When the coordinator logs -5 "Meals Served" for yesterday, and 0 "Meals Served" for today, in one call
    Then the first result has success false and errorKey "PW_Error_Imp_Negative_Value"
    And the second result has success true
    And only the entry with Amount 0 is created

  @card:IMP-001 @api @op:Impact.logImpact @bulk
  Scenario: Staff log 200 outcomes in one call
    Given a coordinator
    And an active Impact Metric "Meals Served"
    And 200 Shifts that ended this week
    When the coordinator logs 10 "Meals Served" for each of the 200 shifts in one call
    Then the answer has 200 results, all with success true
    And 200 Impact Entries exist, one per shift, each with Amount 10
    And the call stays within 4 SOQL queries, 1 DML statement, and 800 ms of CPU

  @card:IMP-001 @api @op:Impact.logImpact @negative
  Scenario: Logging more than 200 outcomes at once is refused
    Given a coordinator
    And an active Impact Metric "Meals Served"
    When the coordinator logs 201 entries in one call
    Then the call is refused with "PW_Error_Too_Many"
    And no Impact Entry is created

  @card:IMP-001 @api @op:Impact.logLedImpact @lead
  Scenario: A shift lead logs outcomes for a shift they lead
    Given a volunteer "Lee Park" with Lead Volunteer true
    And a Shift "Saturday Meal Pack" today with Lead Volunteer "Lee Park"
      """
      Shift = PW_Shift__c (PW_Lead_Contact__c = Lee)
      """
    And an active Impact Metric "Meals Served"
    And Lee is signed in with lead tools
    When Lee logs 120 "Meals Served" for "Saturday Meal Pack" dated today
    Then the answer has 1 result with success true
    And an Impact Entry exists with Metric "Meals Served", Amount 120, Date today, and Shift "Saturday Meal Pack"
    And the call stays within 3 SOQL queries and 1 DML statement

  @card:IMP-001 @api @op:Impact.logLedImpact @lead @negative @security
  Scenario: A shift lead cannot log outcomes for a shift someone else leads
    Given Lee is signed in with lead tools
    And a Shift "Sunday Sort" today with Lead Volunteer "Mia Chen"
    And an active Impact Metric "Meals Served"
    When Lee logs 50 "Meals Served" for "Sunday Sort"
    Then the call is refused with "PW_Error_Hrs_Not_Your_Shift"
    And no Impact Entry is created for "Sunday Sort"

  @card:IMP-001 @api @op:Impact.logLedImpact @lead @negative
  Scenario: A shift lead cannot log a retired outcome or a negative number
    Given Lee is signed in with lead tools and leads the Shift "Saturday Meal Pack" today
    And a retired Impact Metric "Pounds Sorted" and an active Impact Metric "Meals Served"
    When Lee logs 300 "Pounds Sorted" and -1 "Meals Served" for the shift in one call
    Then the first result has errorKey "PW_Error_Imp_Metric_Inactive" and the second has errorKey "PW_Error_Imp_Negative_Value"
    And no Impact Entry is created

  @card:IMP-001 @api @op:Impact.logLedImpact @lead @bulk
  Scenario: A shift lead logs 20 outcomes in one call
    Given Lee is signed in with lead tools and leads the Shift "Saturday Meal Pack" today
    And 20 active Impact Metrics
    When Lee logs 5 of each of the 20 metrics for the shift in one call
    Then the answer has 20 results, all with success true
    And 20 Impact Entries exist on the shift
    And the call stays within 3 SOQL queries, 1 DML statement, and 500 ms of CPU

  @card:IMP-001 @api @op:Impact.logLedImpact @lead @negative
  Scenario: A shift lead logging more than 20 outcomes at once is refused
    Given Lee is signed in with lead tools and leads the Shift "Saturday Meal Pack" today
    When Lee logs 21 entries in one call
    Then the call is refused with "PW_Error_Too_Many" and status 400
    And no Impact Entry is created

  @card:IMP-001 @api @op:Impact.listActiveMetricsForLead @lead
  Scenario: The outcomes a lead may log, for the Close out a shift wizard in the portal
    Given active Impact Metrics "Meals Served" and "Trees Planted" and a retired Impact Metric "Pounds Sorted"
    And Lee is signed in with lead tools
    When Lee's Close out a shift wizard asks which outcomes Lee may log
    Then the answer lists "Meals Served" and "Trees Planted", each with its unit
    And it does not list "Pounds Sorted"
    And the call stays within 1 SOQL query and 0 DML statements

  @card:IMP-001 @api @op:Impact.logLedImpact @op:Impact.listActiveMetricsForLead @lead @negative @security
  Scenario: Impact outcomes refuses a missing, expired, or forged session
    Given Lee has a live lead Portal Session and leads the Shift "Saturday Meal Pack" today
    And these sessions:
      | session                          | how it is made                                             |
      | no session                       | the session field is left out of the POST body             |
      | a blank session                  | the session field is ""                                    |
      | an expired session               | a lead Portal Session for Lee with Expires At 1 minute ago  |
      | a revoked session                | a lead Portal Session for Lee with Revoked true             |
      | a forged session                 | 64 random hex characters no Portal Session digest matches  |
      | a session without the lead scope | a live Portal Session for Lee with Sign-In Type "Magic Link" |
    When each of these sessions calls logLedImpact for "Saturday Meal Pack" and listActiveMetricsForLead
    Then every call is refused with "PW_Error_Not_Authorized" and status 401, with the same body
    And the Impact service is never called and no Impact Entry is created

  # ---------------------------------------------------------------------------
  # IMP-002: the funder report, the hours export, and the printed report
  # ---------------------------------------------------------------------------

  @card:IMP-002 @api @op:Impact.getImpactReport
  Scenario: The funder impact report for a period, programs, or a grant
    Given Portwood Settings has Value of an Hour 34.79 and Small Group Size 10
    And a Program "Food Pantry" where 12 volunteers each have 10 approved hours dated last month
      """
      Time Entry = PW_Time_Entry__c (PW_Contact__c, PW_Program__c, PW_Date__c, PW_Hours__c, PW_Status__c = Approved)
      """
    And one of them also has 5 pending hours dated last month
    And an Impact Metric "Meals Served" for "Food Pantry" with entries of 1,000 dated last month
    And a Program "Tutoring" where 3 volunteers each have 4 approved hours dated last month and a metric "Students Tutored" with 9 entries
    And a coordinator
    When the coordinator asks for the impact report for last month, programs "Food Pantry" and "Tutoring", grant "City Hunger Grant"
    Then the answer has hours 132, hourlyRate 34.79, and valueOfTime 4592.28
    And unduplicatedVolunteers is 15
    And the "Meals Served" row for "Food Pantry" has value 1000 and suppressed false
    And the "Students Tutored" row for "Tutoring" has suppressed true and shows no value, because 3 volunteers is fewer than 10
    And suppressedGroups is 1
    And the pending hours are not counted
    And the call stays within 7 SOQL queries and 0 DML statements

  @card:IMP-002 @api @op:Impact.getImpactReport @negative
  Scenario: An impact report whose end date is before its start date is refused
    Given a coordinator
    When the coordinator asks for the impact report from 2027-03-31 to 2027-03-01
    Then the call is refused with "PW_Error_Validation"

  @card:IMP-002 @api @op:Impact.getImpactReport @bulk
  Scenario: The impact report over 200 time entries and 200 impact entries stays in budget
    Given a Program "Food Pantry" with 20 volunteers and 200 approved Time Entries dated last month
    And 200 Impact Entries for "Meals Served" in "Food Pantry" dated last month
    And a coordinator
    When the coordinator asks for the impact report for last month and "Food Pantry"
    Then the answer adds up all 200 time entries and all 200 impact entries
    And the call stays within 7 SOQL queries, 0 DML statements, and 6000 ms of CPU

  @card:IMP-002 @api @op:Impact.getImpactReport @negative @security
  Scenario: A user without a Portwood permission set gets an empty impact report
    Given a Program "Food Pantry" with approved hours and impact entries last month
    And a user with no Portwood permission set
    When that user asks for the impact report for last month and "Food Pantry"
    Then the call is refused with "PW_Error_Not_Authorized" before the service runs
    And the answer holds no hours, people, or outcome rows

  @card:IMP-002 @api @op:Impact.exportHoursCsv
  Scenario: The grant hours export - volunteer, date, program, hours, value - as CSV
    Given Portwood Settings has Value of an Hour 34.79
    And a Program "Food Pantry" with 3 approved Time Entries last month: Ana Ruiz 4 hours, Ben Cole 2.5 hours, Ana Ruiz 1 hour
    And 1 pending Time Entry for Cara Diaz last month
    And a coordinator
    When the coordinator exports the hours for last month and "Food Pantry" as CSV
    Then the answer is a file link to a new ContentVersion whose file name ends in ".csv"
    And the CSV has the header "Volunteer,Date,Program,Hours,Value"
    And it has 3 rows: Ana Ruiz 4 hours value 139.16, Ben Cole 2.5 hours value 86.98, and Ana Ruiz 1 hour value 34.79
    And Cara Diaz is not in it
    And the call stays within 4 SOQL queries and 1 DML statement

  @card:IMP-002 @api @op:Impact.generateFunderDocument
  Scenario: Print the impact report through the document provider (PDF natively, branded with DocGen)
    Given a Program "Food Pantry" with approved hours and impact entries last month
    And Portwood Settings has Organization Name "Riverside Food Bank"
    And Portwood DocGen is not installed
    And a coordinator
    When the coordinator prints the impact report for last month and "Food Pantry" as "Pdf"
    Then the answer is a file link to a new ContentVersion whose file name ends in ".pdf"
    And the PDF shows "Riverside Food Bank", the date range, the hours, the value of time, and the outcome rows
    And the call stays within 7 SOQL queries and 1 DML statement

  @card:IMP-002 @api @op:Impact.generateFunderDocument @negative
  Scenario: Printing the impact report as Word without a document provider is refused
    Given Portwood DocGen is not installed
    And a coordinator
    When the coordinator prints the impact report for last month as "Word"
    Then the call is refused with "PW_Error_Rec_No_Document_Provider"
    And no ContentVersion is created

  # ---------------------------------------------------------------------------
  # IMP-003: Choose what impact to count (Console)
  # ---------------------------------------------------------------------------

  @card:IMP-003 @api @ui @op:Impact.saveMetric @op:Impact.listMetrics
  Scenario: An admin adds a Meals served metric for one program
    Given an admin
    And a Program "Food Pantry"
    When the admin opens Impact metrics, adds "Meals Served" with unit "meals" for the program "Food Pantry", and clicks Save
    Then the list shows "Meals Served" with unit "meals", Active, and a total of 0
    And an Impact Metric "Meals Served" exists with Unit "meals", Program "Food Pantry", and Active true

  @card:IMP-003 @api @ui @op:Impact.logImpact
  Scenario: A coordinator logs 120 meals for a shift
    Given a coordinator
    And an active Impact Metric "Meals Served"
    And a Shift "Saturday Meal Pack" that ended yesterday
    When the coordinator opens Impact metrics, clicks Log impact, picks "Meals Served" and "Saturday Meal Pack", enters 120, and clicks Save
    Then the screen says the entry is saved and "Meals Served" shows 120 more this year
    And an Impact Entry exists with Amount 120 for "Saturday Meal Pack"

  @card:IMP-003 @api @ui @op:Impact.saveMetric @op:Impact.listMetrics
  Scenario: A metric with entries cannot be deleted, only retired
    Given an admin
    And an active Impact Metric "Pounds Sorted" with 3 Impact Entries
    When the admin opens "Pounds Sorted" on Impact metrics and clicks Retire
    Then the screen offers Retire and no Delete for a metric with entries
    And saveMetric is called with active false, and the metric has Active false and all 3 entries still exist
    And a coordinator has no Delete permission on Impact Metric, so the standard record page offers no Delete either
    And the list shows "Pounds Sorted" as Retired with its total

  @card:IMP-003 @api @ui @op:Impact.logImpact @negative
  Scenario: Impact metrics shows a negative number error on the step
    Given a coordinator
    And an active Impact Metric "Meals Served" and a retired Impact Metric "Pounds Sorted"
    And the coordinator is logging "Meals Served" on Impact metrics
    When the coordinator enters -5 and clicks Save
    Then the step shows the message for "PW_Error_Imp_Negative_Value" in plain words next to the number
    And the metric picker does not offer the retired "Pounds Sorted"
    And no Impact Entry is created

  @card:IMP-003 @ui @op:Impact.listMetrics @a11y
  Scenario: Impact metrics works with the keyboard alone
    Given a coordinator
    And 200 metrics in the fixtures
    When the coordinator uses Impact metrics with only the keyboard
    Then every control is reachable with visible focus and the list of 200 rows is paged and sorted
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------
  # IMP-004: Make an impact report for funders (Console)
  # ---------------------------------------------------------------------------

  @card:IMP-004 @api @ui @op:Impact.getImpactReport
  Scenario: A coordinator gets last year totals for one program
    Given a coordinator
    And a Program "Food Pantry" with 12 volunteers who have 120 approved hours dated last year and 1,000 "Meals Served" dated last year
    And 30 approved hours dated this year
    When the coordinator opens the Impact report, picks last year and "Food Pantry", and clicks Show
    Then the page shows 120 hours, 12 volunteers, the value of their time, and 1,000 meals served
    And the 30 hours from this year are not counted

  @card:IMP-004 @api @ui @op:Impact.exportHoursCsv
  Scenario: The CSV has one row per entry
    Given a coordinator
    And a Program "Food Pantry" with 7 approved Time Entries last month
    When the coordinator opens the Impact report for last month and "Food Pantry" and clicks Download CSV
    Then a CSV downloads with the header "Volunteer,Date,Program,Hours,Value" and 7 rows

  @card:IMP-004 @api @ui @op:Impact.generateFunderDocument
  Scenario: The printed report uses the org logo
    Given a coordinator
    And Portwood Settings has Organization Name "Riverside Food Bank"
    And Portwood Settings has Logo File set to the Id of the org's logo image (a Salesforce File)
    When the coordinator opens the Impact report for last month and clicks Print as PDF
    Then a PDF downloads whose first page shows the org logo and "Riverside Food Bank"

  @card:IMP-004 @api @ui @op:Impact.generateFunderDocument @negative
  Scenario: Printing as Word without DocGen explains what is missing
    Given a coordinator
    And Portwood DocGen is not installed
    And the Impact report shows last month for "Food Pantry"
    When the coordinator clicks Print as Word
    Then the step shows the message for "PW_Error_Rec_No_Document_Provider" in plain words
    And Print as PDF still works

  @card:IMP-004 @ui @op:Impact.getImpactReport @negative
  Scenario: The Impact report refuses an end date before the start date
    Given a coordinator
    When the coordinator picks 2027-03-31 to 2027-03-01 on the Impact report and clicks Show
    Then the step shows the message for "PW_Error_Validation" on the dates
    And no report is shown

  @card:IMP-004 @ui @op:Impact.getImpactReport @a11y
  Scenario: The Impact report works with the keyboard alone
    Given a coordinator
    When the coordinator uses the Impact report with only the keyboard
    Then every control is reachable with visible focus
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------
  # IMP-005: Report on outcomes (reports and dashboard)
  # ---------------------------------------------------------------------------

  @card:IMP-005 @api @ui
  Scenario: Meals served by month shows
    Given a coordinator
    And an Impact Metric "Meals Served" with entries of 100 in January, 150 in February, and 200 in March of this year
    When the coordinator opens the Impact dashboard and clicks the Meals Served by month chart
    Then the Impact Entries by Metric and Month report (PW_Impact_By_Metric_And_Month) opens in the PW_Impact_Reports folder
    And it shows "Meals Served" with 100 for January, 150 for February, and 200 for March

  @card:IMP-005 @api @ui @op:Impact.getImpactReport
  Scenario: Totals match the impact report screen
    Given a coordinator
    And a Program "Food Pantry" with an Impact Metric "Meals Served" and 1,000 meals logged last month
    When the coordinator runs the Impact Entries by Metric and Month report for last month
    Then its "Meals Served" total for "Food Pantry" is 1,000
    And it equals the "Meals Served" row value getImpactReport answers for last month and "Food Pantry"
    And the dashboard component shows the same number its source report shows

  @card:IMP-005 @api @ui
  Scenario: A retired metric still shows its past entries
    Given a coordinator
    And a retired Impact Metric "Pounds Sorted" (Active false) with entries of 300 last month
    When the coordinator runs the Impact Entries by Metric and Month report for last month
    Then it shows "Pounds Sorted" with 300

  @card:IMP-005 @api @bulk
  Scenario: The impact reports run with 2,000 entries
    Given the regression org is seeded with 2,000 Impact Entries across 4 metrics and 12 months
    When each report in the PW_Impact_Reports folder runs
    Then each finishes inside the standard report limits with totals that add up to the seeded amounts

  @card:IMP-005 @api @ui @negative @security
  Scenario: A user without a Portwood permission set cannot open the impact reports
    Given a user with no Portwood permission set
    When that user looks for the PW_Impact_Reports and PW_Impact_Dashboards folders
    Then neither folder is shown to them
    And no impact report uses a field a Portwood permission set hides from coordinators

  # ---------------------------------------------------------------------------------------------
  # IMP-007 Impact report folders are for staff only
  # ---------------------------------------------------------------------------------------------

  @card:IMP-007 @api
  Scenario: Only staff can open the impact reports
    Given a coordinator "Kim Diaz" in PW_All_Staff and a user "Una Unlisted" with no Portwood permission set group
    When each looks for the Impact report and dashboard folders
    Then "Kim Diaz" can open both folders and run the reports, but not change the folders
    And "Una Unlisted" sees neither folder

  @card:IMP-008 @api @op:Impact.getImpactReport @op:Hours.sumHours
  Scenario: The impact report counts shift hours and logged hours the same way as the hours screens
    Given Portwood Settings has Value of an Hour 34.79
    And a Program "Food Pantry" where "Ana Ruiz" has a Completed Assignment with 3.00 Approved hours and an Approved Time Entry of 2.00 hours, both dated last month
    And a coordinator
    When the coordinator asks for the impact report for last month and "Food Pantry"
    Then the report's hours are 5.00 and its valueOfTime is 173.95, the same as Hours.getHoursTotals answers for Ana for last month
