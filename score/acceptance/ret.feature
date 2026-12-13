@module:ret
Feature: Retention
  Helps staff keep volunteers coming back: reliability and lapse-risk scores from attendance,
  cancellations, and recency, friendly nudges, automatic moves between Active and Inactive, flags
  for volunteers who also give, and private staff notes and tags that never reach the portal.

  # ---------------------------------------------------------------------------------------------
  # RET-001 Retention service: scores
  # ---------------------------------------------------------------------------------------------

  @card:RET-001 @api @op:Retention.listAtRiskVolunteers
  Scenario: Volunteers likely to lapse, with suggested nudges
    Given a coordinator
    And a program "Food Rescue"
    And these volunteers in "Food Rescue":
      | Name      | Lapse Risk | Reliability Score | Last Shift Date | No-Shows |
      | Ana Ruiz  | High       | 55                | 95 days ago     | 3        |
      | Ben Cole  | Medium     | 80                | 50 days ago     | 1        |
      | Cara Diaz | Low        | 98                | 6 days ago      | 0        |
    And those columns are these Contact fields
      """
      Lapse Risk = Contact.PW_Lapse_Risk__c
      Reliability Score = Contact.PW_Reliability_Score__c
      Last Shift Date = Contact.PW_Last_Shift_Date__c
      No-Shows = Contact.PW_No_Show_Count__c
      A volunteer is "in" a program when they have an Assignment on a Shift of one of its Roles
      """
    When the coordinator lists at-risk volunteers with minimum risk "Medium" for "Food Rescue", at most 50
      """
      { "filter": { "minimumRisk": "Medium", "programIds": ["{Food Rescue}"], "limitCount": 50 } }
      """
    Then the answer has 2 VolunteerRisks, Ana first and then Ben
    And Ana's entry has reliabilityScore 55, lapseRisk "High", lastServedOn 95 days ago, noShows 3, and a suggestedNudgeKey
    And Cara is not in the answer

  @card:RET-001 @api @op:Retention.listAtRiskVolunteers @negative
  Scenario: At-risk list is refused when the limit is zero
    Given a coordinator
    When the coordinator lists at-risk volunteers with minimum risk "High" and a limit of 0
      """
      { "filter": { "minimumRisk": "High", "programIds": [], "limitCount": 0 } }
      """
    Then the call is refused with "PW_Error_Validation"

  @card:RET-001 @api @op:Retention.listAtRiskVolunteers @negative @security
  Scenario: At-risk list shows nothing to a user without a Portwood permission set
    Given a user with no Portwood permission set
      """
      None of PW_Admin, PW_Coordinator, PW_Chapter_Coordinator
      """
    And a volunteer "Ana Ruiz" with Lapse Risk "High"
    When that user lists at-risk volunteers with minimum risk "Low", at most 50
    Then the answer has no VolunteerRisks, or the call is refused
    And Ana's name is not in the answer
    And no Contact is changed

  @card:RET-001 @api @op:Retention.scoreVolunteers @system
  Scenario: Weekly, compute reliability and lapse risk from attendance, cancellations, and recency
    Given Portwood Settings has Days Until Lapsed 120
      """
      PW_Settings__mdt.Default.PW_Lapse_Days__c = 120
      """
    And a volunteer "Ana Ruiz" with 10 Assignments in the last year, all with Status "Completed", the last one 7 days ago
    And a volunteer "Ben Cole" with 6 Assignments in the last year: 2 "Completed", 3 "No Show", and 1 "Cancelled" the day before its shift, the last one 130 days ago
      """
      Assignment = PW_Assignment__c (PW_Status__c, PW_Cancelled_On__c); Shift = PW_Shift__c (PW_Start__c)
      """
    When the system scores Ana and Ben
    Then Ana's Reliability Score is 100 and her Lapse Risk is "Low"
    And Ben's Reliability Score is lower than Ana's and his Lapse Risk is "High"
      """
      Contact.PW_Reliability_Score__c (0 to 100), Contact.PW_Lapse_Risk__c
      """
    And the answer is 2, the number of volunteers scored

  @card:RET-001 @api @op:Retention.scoreVolunteers @system @negative
  Scenario: Scoring is refused for more than 200 people
    Given 201 volunteers
    When the system scores all 201 volunteers in one call
    Then the call is refused with "PW_Error_Too_Many"
    And no Contact's Reliability Score or Lapse Risk changes

  @card:RET-001 @api @op:Retention.scoreVolunteers @system @bulk
  Scenario: Score 200 volunteers in one call
    Given 200 volunteers, each with 5 completed Assignments and 1 no-show in the last year
    When the system scores all 200 volunteers in one call
    Then each of the 200 volunteers has a Reliability Score and a Lapse Risk
    And the answer is 200
    And the call stays within 3 SOQL queries, 1 DML statement, 6000 ms of CPU, and 40000 rows

  @card:RET-001 @api @op:Retention.scoreVolunteers @system @bulk
  Scenario: The weekly scoring job scores 200 volunteers in one batch
    Given 200 volunteers with Assignments in the last year and no Reliability Score yet
      """
      Job = PW_RetentionScoringJob (weekly Sunday 04:00, batch size 200), registered in the job catalog
      """
    When PW_RetentionScoringJob runs one batch of 200 volunteers
    Then each of the 200 volunteers has a Reliability Score and a Lapse Risk
    And the batch stays within the budget of Retention.scoreVolunteers: 3 SOQL queries, 1 DML statement, and 6000 ms of CPU

  @card:RET-001 @api @op:Retention.runLifecycle @system
  Scenario: Nightly, move volunteers between Active and Inactive by time since they last served
    Given Portwood Settings has Days Until Lapsed 120
    And these volunteers:
      | Name      | Volunteer Status | Last Shift Date |
      | Ana Ruiz  | Active           | 121 days ago    |
      | Ben Cole  | Active           | 30 days ago     |
      | Cara Diaz | Inactive         | 2 days ago      |
      | Dev Shah  | Do Not Place     | 300 days ago    |
    And those columns are these Contact fields
      """
      Volunteer Status = Contact.PW_Volunteer_Status__c
      Last Shift Date = Contact.PW_Last_Shift_Date__c
      """
    When the system runs the lifecycle pass as of today
    Then Ana's Volunteer Status is "Inactive"
    And Ben's Volunteer Status is still "Active"
    And Cara's Volunteer Status is "Active"
    And Dev's Volunteer Status is still "Do Not Place"
    And the answer is a LifecycleResult with inactivated 1 and reactivated 1

  @card:RET-001 @api @op:Retention.runLifecycle @system @bulk
  Scenario: The nightly lifecycle job moves 200 lapsed volunteers in one batch
    Given Portwood Settings has Days Until Lapsed 120
    And 200 volunteers with Volunteer Status "Active" and Last Shift Date 200 days ago
      """
      Job = PW_LifecycleJob (nightly 04:30, batch size 200), registered in the job catalog
      """
    When PW_LifecycleJob runs one batch of 200 volunteers
    Then each of the 200 volunteers has Volunteer Status "Inactive"
    And the batch stays within the budget of Retention.runLifecycle: 2 SOQL queries, 1 DML statement, and 6000 ms of CPU

  @card:RET-001 @api @op:Retention.sendNudges
  Scenario: Send a personal nudge or a template to lapsed volunteers
    Given a coordinator
    And volunteers "Ana Ruiz" and "Ben Cole", both with Lapse Risk "High", an email address, and News Email Opt-In true
    When the coordinator sends Ana and Ben the "We miss you" nudge with the personal note "We have new Saturday shifts. Hope to see you!"
      """
      { "request": { "contactIds": ["{Ana Ruiz}", "{Ben Cole}"], "templateKey": "PW_We_Miss_You", "personalNote": "We have new Saturday shifts. Hope to see you!" } }
      """
    Then a "We miss you" email (PW_We_Miss_You) is queued for Ana and for Ben, each carrying the personal note
    And the answer has 2 RecordResults, both with success true

  @card:RET-001 @api @op:Retention.sendNudges @negative
  Scenario: A nudge skips a person who does not allow messages
    Given a coordinator
    And a volunteer "Ana Ruiz" who allows messages
    And a volunteer "Ben Cole" who opted out of email
    When the coordinator sends Ana and Ben the "We miss you" nudge
    Then a "We miss you" email (PW_We_Miss_You) is queued for Ana
    And no email is queued for Ben
    And the answer has 2 RecordResults: Ana's with success true, and Ben's with success false

  @card:RET-001 @api @op:Retention.sendNudges @negative
  Scenario: Send nudges is refused when nobody can get email
    Given a coordinator
    And a volunteer "Ana Ruiz" with no email address
    And a volunteer "Ben Cole" who opted out of email
    When the coordinator sends Ana and Ben the "We miss you" nudge
    Then the call is refused with "PW_Error_Msg_No_Recipients"
    And no email is queued

  @card:RET-001 @api @op:Retention.sendNudges @negative
  Scenario: Send nudges is refused for more than 200 people
    Given a coordinator
    And 201 volunteers
    When the coordinator sends all 201 volunteers the "We miss you" nudge in one call
    Then the call is refused with "PW_Error_Too_Many"
    And no email is queued

  @card:RET-001 @api @op:Retention.refreshDonorFlags @system
  Scenario: Flag volunteers who also give, from Portwood gifts or, when present, NPSP or Nonprofit Cloud gifts read dynamically
    Given an org without NPSP or Nonprofit Cloud
    And a volunteer "Ana Ruiz" with a Gift of 50 dollars, Status "Received", dated 40 days ago
      """
      Gift = PW_Gift__c (PW_Contact__c, PW_Amount__c = 50, PW_Status__c = Received, PW_Gift_Date__c = today - 40 days)
      """
    And a volunteer "Ben Cole" with no gifts
    When the system refreshes donor flags for Ana and Ben
    Then Ana's Is Donor is true and Ben's Is Donor is false
      """
      Contact.PW_Is_Donor__c
      """
    And the answer has a DonorFlag for Ana with donor true, source "Portwood", and lastGiftDate 40 days ago
    And the answer has a DonorFlag for Ben with donor false and source "None"
    And no query names an NPSP or Nonprofit Cloud object, because neither is installed

  @card:RET-001 @api @op:Retention.refreshDonorFlags @system @rehearsal
  Scenario: Gifts recorded in NPSP flag a volunteer as a donor
    Given an org where NPSP is installed beside Portwood (the nightly rehearsal's NPSP org)
    And a volunteer "Ana Ruiz" with a closed-won NPSP donation of 25 dollars dated 10 days ago and no Portwood Gift
    When the system refreshes donor flags for Ana
    Then Ana's Is Donor is true
    And the answer has a DonorFlag for Ana with donor true, source "NPSP", and lastGiftDate 10 days ago
    And Portwood names no NPSP type in its code; the gift is found through a describe-guarded dynamic query

  @card:RET-001 @api @op:Retention.refreshDonorFlags @system @negative
  Scenario: Donor flags are refused for more than 200 people
    Given 201 volunteers
    When the system refreshes donor flags for all 201 volunteers in one call
    Then the call is refused with "PW_Error_Too_Many"
    And no Contact's Is Donor changes

  @card:RET-001 @api @op:Retention.refreshDonorFlags @system @bulk
  Scenario: Refresh donor flags for 200 volunteers in one call
    Given 200 volunteers, half of them with a received Gift in the last year
    When the system refreshes donor flags for all 200 volunteers in one call
    Then the 100 givers have Is Donor true and the other 100 have Is Donor false
    And the answer has 200 DonorFlags
    And the call stays within 4 SOQL queries, 1 DML statement, and 4000 ms of CPU

  @card:RET-001 @api @op:Retention.refreshDonorFlags @system @bulk
  Scenario: The weekly donor flag job flags 200 volunteers in one batch
    Given 200 volunteers, each with a received Gift last month
      """
      Job = PW_DonorFlagJob (weekly Sunday 05:00, batch size 200), registered in the job catalog
      """
    When PW_DonorFlagJob runs one batch of 200 volunteers
    Then each of the 200 volunteers has Is Donor true
    And the batch stays within the budget of Retention.refreshDonorFlags: 4 SOQL queries, 1 DML statement, and 4000 ms of CPU

  # ---------------------------------------------------------------------------------------------
  # RET-002 Retention service: notes
  # ---------------------------------------------------------------------------------------------

  @card:RET-002 @api @op:Retention.addStaffNote
  Scenario: Add a private staff note to a volunteer
    Given a coordinator
    And a volunteer "Ana Ruiz"
    When the coordinator adds the note "Prefers mornings. Ask her about leading the Saturday sort." to Ana
      """
      { "input": { "contactId": "{Ana Ruiz}", "body": "Prefers mornings. Ask her about leading the Saturday sort." } }
      """
    Then Ana has a Staff Note with that text
      """
      Staff Note = PW_Staff_Note__c (PW_Contact__c = Ana, PW_Body__c)
      """
    And the answer is a StaffNoteView with the note's Id, its text, the coordinator's name as authorName, and createdAt now

  @card:RET-002 @api @op:Retention.addStaffNote @negative
  Scenario: Add staff note is refused when the note is blank
    Given a coordinator
    And a volunteer "Ana Ruiz"
    When the coordinator adds a blank note to Ana
      """
      { "input": { "contactId": "{Ana Ruiz}", "body": "" } }
      """
    Then the call is refused with "PW_Error_Validation"
    And Ana has no Staff Note

  @card:RET-002 @api @op:Retention.addStaffNote @negative @security
  Scenario: Add staff note changes nothing for a user without a Portwood permission set
    Given a user with no Portwood permission set
    And a volunteer "Ana Ruiz"
    When that user adds the note "Test" to Ana
    Then the call is refused
    And Ana has no Staff Note

  @card:RET-002 @api @op:Retention.addStaffNote @bulk
  Scenario: Add a staff note to a volunteer who already has 200 notes
    Given a coordinator
    And a volunteer "Ana Ruiz" with 200 Staff Notes
    When the coordinator adds the note "Note 201" to Ana
    Then Ana has 201 Staff Notes
    And the call stays within 1 SOQL query, 1 DML statement, and 300 ms of CPU

  @card:RET-002 @api @op:Retention.listStaffNotes
  Scenario: A volunteer's private staff notes, newest first
    Given a coordinator
    And a volunteer "Ana Ruiz" with these Staff Notes:
      | Note                         | Created     |
      | Asked about Spanish shifts.  | 10 days ago |
      | Great with new volunteers.   | 3 days ago  |
      | Called about her new hours.  | today       |
    And a volunteer "Ben Cole" with the Staff Note "Ben's note"
    When the coordinator lists Ana's staff notes
    Then the answer has 3 StaffNoteViews in this order: "Called about her new hours.", "Great with new volunteers.", "Asked about Spanish shifts."
    And each has an authorName and createdAt
    And "Ben's note" is not in the answer

  @card:RET-002 @api @op:Retention.listStaffNotes @negative
  Scenario: Staff notes for a person who was deleted are refused
    Given a coordinator
    And a person "Gone Person" who was deleted
    When the coordinator lists Gone Person's staff notes
    Then the call is refused with "PW_Error_Not_Found"

  @card:RET-002 @api @op:Retention.tagRecords
  Scenario: Put tags on volunteers, programs, roles, or shifts; new tags are made as needed
    Given a coordinator
    And a tag "Board Member" exists
    And a volunteer "Ana Ruiz", a program "Food Rescue", a role "Driver" in "Food Rescue", and a shift "Saturday Sort"
    And no tag "Spanish Speaker" exists yet
    When the coordinator tags Ana, "Food Rescue", "Driver", and "Saturday Sort" with "Spanish Speaker" and "Board Member"
      """
      { "request": { "recordIds": ["{Ana Ruiz}", "{Food Rescue}", "{Driver}", "{Saturday Sort}"], "tagNames": ["Spanish Speaker", "Board Member"] } }
      """
    Then a Tag "Spanish Speaker" exists, Active
    And there is still exactly one Tag "Board Member"
    And each of the four records has a Tag Link to "Spanish Speaker" and one to "Board Member"
      """
      Tag = PW_Tag__c (Name, PW_Active__c)
      Tag Link = PW_Tag_Link__c (PW_Tag__c, and one of PW_Contact__c, PW_Program__c, PW_Role__c, PW_Shift__c)
      """
    And the answer has 4 RecordResults with success true

  @card:RET-002 @api @op:Retention.tagRecords
  Scenario: Tagging a record again does not make a second link
    Given a coordinator
    And a volunteer "Ana Ruiz" tagged "Spanish Speaker"
    When the coordinator tags Ana with "Spanish Speaker" again
    Then Ana has exactly one Tag Link to "Spanish Speaker"
    And the answer has 1 RecordResult with success true

  @card:RET-002 @api @op:Retention.tagRecords @negative
  Scenario: Tag records is refused: Keep tags under 40 letters
    Given a coordinator
    And a volunteer "Ana Ruiz"
    When the coordinator tags Ana with a 41-letter tag name "Speaks Spanish and Portuguese and Italian"
    Then the call is refused with "PW_Error_Ret_Tag_Too_Long"
    And no Tag and no Tag Link is created

  @card:RET-002 @api @op:Retention.tagRecords @negative
  Scenario: Tag records is refused: Only volunteers, programs, roles, and shifts can carry tags
    Given a coordinator
    And an Account "Acme Corp"
    When the coordinator tags "Acme Corp" with "Spanish Speaker"
      """
      recordIds holds an Account Id, which is not a Contact, PW_Program__c, PW_Role__c, or PW_Shift__c
      """
    Then the call is refused with "PW_Error_Ret_Untaggable_Record"
    And no Tag and no Tag Link is created

  @card:RET-002 @api @op:Retention.tagRecords @negative
  Scenario: Tag records is refused for more than 200 records
    Given a coordinator
    And 201 volunteers
    When the coordinator tags all 201 volunteers with "Spanish Speaker" in one call
    Then the call is refused with "PW_Error_Too_Many"
    And no Tag Link is created

  @card:RET-002 @api @op:Retention.tagRecords @bulk
  Scenario: Tag 200 volunteers in one call
    Given a coordinator
    And 200 volunteers
    When the coordinator tags all 200 volunteers with "Spring Drive" and "Driver"
    Then each of the 200 volunteers has a Tag Link to "Spring Drive" and one to "Driver"
    And the answer has 200 RecordResults with success true
    And the call stays within 2 SOQL queries, 2 DML statements, and 1000 ms of CPU

  @card:RET-002 @api @op:Retention.listTags
  Scenario: Tags with how often each is used
    Given a coordinator
    And a tag "Spanish Speaker" on 3 volunteers and 1 shift
    And a tag "Board Member" on 2 volunteers
    And a tag "Unused" on nothing
    When the coordinator lists the tags
    Then the answer has TagViews "Spanish Speaker" with uses 4, "Board Member" with uses 2, and "Unused" with uses 0

  # ---------------------------------------------------------------------------------------------
  # RET-003 Keep volunteers coming back (Console screen)
  # ---------------------------------------------------------------------------------------------

  @card:RET-003 @api @ui @op:Retention.listAtRiskVolunteers
  Scenario: A coordinator sees people with no shift in 60 days
    Given a coordinator has the Console open on Retention
      """
      {{org}}/lightning/n/PW_Console#/retention
      """
    And a volunteer "Ana Ruiz" with Lapse Risk "High" and Last Shift Date 61 days ago
    And a volunteer "Ben Cole" with Lapse Risk "Medium", Last Shift Date 20 days ago, and 4 No-Shows
    And a volunteer "Cara Diaz" with Lapse Risk "Low" and Last Shift Date 5 days ago
    When the coordinator opens the At risk list
    Then the list shows Ana with the reason "No shift in 60 days" and Ben with the reason "Many no-shows"
    And Cara is not on the list

  @card:RET-003 @api @ui @op:Retention.sendNudges
  Scenario: A nudge goes only to people who allow messages
    Given a coordinator has the Console open on Retention
    And at-risk volunteers "Ana Ruiz", "Ben Cole", and "Cara Diaz" who allow messages
    And an at-risk volunteer "Dev Shah" who opted out of email
    When the coordinator checks Ana, Ben, Cara, and Dev, clicks Send nudge, picks "We miss you", and confirms
    Then the screen says the nudge went to 3 people and 1 was skipped because they do not get email
    And a "We miss you" email (PW_We_Miss_You) is queued for Ana, Ben, and Cara
    And no email is queued for Dev

  @card:RET-003 @api @ui @op:Retention.listAtRiskVolunteers @op:Retention.sendNudges
  Scenario: A nudged person shows when they were nudged
    Given a coordinator has the Console open on Retention
    And an at-risk volunteer "Ana Ruiz" who allows messages
    And the coordinator sent Ana the "We miss you" nudge today
    When the coordinator reloads the At risk list
    Then Ana's row shows she was nudged today
      """
      Contact.PW_Last_Nudged_On__c = now; VolunteerRisk.lastNudgedOn = today
      """

  @card:RET-003 @api @ui @op:Retention.sendNudges @negative
  Scenario: A nudge to people who cannot get email says so
    Given a coordinator has the Console open on Retention
    And an at-risk volunteer "Dev Shah" who opted out of email
    When the coordinator checks Dev, clicks Send nudge, picks "We miss you", and confirms
    Then the step shows the message for "PW_Error_Msg_No_Recipients"
    And no email is queued

  @card:RET-003 @api @ui @op:Retention.sendNudges @negative
  Scenario: A nudge to more than 200 people says to pick fewer
    Given a coordinator has the Console open on Retention
    And 201 at-risk volunteers
    When the coordinator checks all 201 and clicks Send nudge
    Then the step shows the message for "PW_Error_Too_Many"
    And no email is queued

  @card:RET-003 @ui @op:Retention.listAtRiskVolunteers @bulk
  Scenario: An at-risk list of 200 people stays usable
    Given a coordinator has the Console open on Retention
    And 200 volunteers with Lapse Risk "High"
    When the coordinator opens the At risk list
    Then the list shows the people a page at a time, highest risk first
    And the coordinator can reach every page and every row with the keyboard alone

  @card:RET-003 @ui @a11y
  Scenario: The Retention screen works with the keyboard alone
    Given a coordinator has the Console open on Retention
    When the coordinator checks two people and sends a nudge using only the keyboard
    Then every control is reachable with Tab and shows a visible focus ring
    And axe finds no WCAG 2.1 AA violations on the At risk list or the Send nudge box

  # ---------------------------------------------------------------------------------------------
  # RET-004 Keep private notes and tags (record-page component pwStaffNotes)
  # ---------------------------------------------------------------------------------------------

  @card:RET-004 @api @ui @op:Retention.addStaffNote @op:Retention.listStaffNotes
  Scenario: A coordinator adds a note only staff can see
    Given a coordinator has the Contact record page open for "Ana Ruiz"
      """
      {{org}}/lightning/o/Contact/list, then Ana Ruiz; the page holds the pwStaffNotes component
      """
    When the coordinator types "Prefers mornings." in Staff notes and clicks Add
    Then the Staff notes card shows "Prefers mornings." at the top, with the coordinator's name and today's date
    And Ana has a Staff Note with that text

  @card:RET-004 @api @ui @op:Retention.tagRecords @op:Retention.listTags
  Scenario: A coordinator tags a person Spanish speaker
    Given a coordinator has the Contact record page open for "Ana Ruiz"
    And a tag "Spanish Speaker" used on 2 other volunteers
    When the coordinator clicks Add tag, picks "Spanish Speaker", and saves
    Then the card shows the tag "Spanish Speaker" on Ana
    And Ana has a Tag Link to "Spanish Speaker"
    And listTags shows "Spanish Speaker" with uses 3

  @card:RET-004 @api @ui @guest @security
  Scenario: Notes never show in the portal
    Given a volunteer "Ana Ruiz" with the Staff Note "Prefers mornings."
    And Ana is signed in to the portal
    When Ana opens every page of the portal, My Dashboard and Profile among them
    Then the text "Prefers mornings." appears on no portal page and in no portal answer
    And the Portwood Volunteer (Portal) and Portwood Guest permission sets give no access to Staff Note
      """
      PW_Volunteer_Portal and PW_Guest have no object or field permission on PW_Staff_Note__c
      """

  @card:RET-004 @api @ui @op:Retention.tagRecords @negative
  Scenario: A tag that is too long says what to fix
    Given a coordinator has the Contact record page open for "Ana Ruiz"
    When the coordinator clicks Add tag, types a 41-letter tag name, and saves
    Then the card shows the message for "PW_Error_Ret_Tag_Too_Long"
    And Ana has no Tag Link

  @card:RET-004 @api @ui @op:Retention.addStaffNote @negative
  Scenario: A blank note says what to fix
    Given a coordinator has the Contact record page open for "Ana Ruiz"
    When the coordinator clicks Add with an empty note
    Then the card shows the message for "PW_Error_Validation"
    And Ana has no Staff Note

  @card:RET-004 @ui @op:Retention.listStaffNotes @bulk
  Scenario: A person with 200 notes still shows the notes card
    Given a coordinator has the Contact record page open for "Ana Ruiz"
    And Ana has 200 Staff Notes
    When the coordinator scrolls the Staff notes card
    Then the card shows the newest notes first, a page at a time
    And the coordinator can reach every page with the keyboard alone

  @card:RET-004 @ui @a11y
  Scenario: The Staff notes card works with the keyboard alone
    Given a coordinator has the Contact record page open for "Ana Ruiz"
    When the coordinator adds a note and a tag using only the keyboard
    Then every control is reachable with Tab and shows a visible focus ring
    And the Jest accessibility check (sa11y) on pwStaffNotes finds no violations

  # ---------------------------------------------------------------------------------------------
  # RET-005 Report on who is coming back (reports and dashboard)
  # ---------------------------------------------------------------------------------------------

  @card:RET-005 @api @ui
  Scenario: People by lifecycle stage shows
    Given a coordinator
    And volunteers with Volunteer Status: 5 "Prospect", 3 "Applicant", 20 "Active", 8 "Inactive", and 1 "Do Not Place"
    When the coordinator opens the "People by lifecycle stage" report in the Portwood Retention Reports folder
      """
      {{org}}/lightning/o/Report/home; folder PW_Retention_Reports; report type PW_Contacts_With_Retention
      """
    Then the report shows 5 Prospect, 3 Applicant, 20 Active, 8 Inactive, and 1 Do Not Place
    And the Retention dashboard's lifecycle chart shows the same numbers

  @card:RET-005 @api @ui
  Scenario: Lapse risk lists the top 50
    Given a coordinator
    And 60 volunteers with Lapse Risk "High" and 40 with Lapse Risk "Low"
    When the coordinator opens the "People at risk" report
    Then the report lists 50 people, all with Lapse Risk "High", longest since their last shift first
    And no one with Lapse Risk "Low" is listed

  @card:RET-005 @api @ui
  Scenario: Reliability shows by program
    Given a coordinator
    And programs "Food Rescue" and "Tutoring"
    And 10 volunteers serving in "Food Rescue" with Reliability Score 90 and 10 serving in "Tutoring" with Reliability Score 70
    When the coordinator opens the "Reliability by program" report
    Then the report shows average reliability 90 for "Food Rescue" and 70 for "Tutoring"
    And the Retention dashboard's reliability chart shows the same numbers

  @card:RET-005 @api @ui @negative @security
  Scenario: Someone without a Portwood permission set cannot open the retention reports
    Given a user with no Portwood permission set
    When that user opens Reports and looks for the Portwood Retention Reports folder
    Then the folder and its reports are not shown to them
    And the Retention dashboard folder is not shown to them

  @card:RET-005 @api @ui @negative @security
  Scenario: Every retention report runs for a coordinator
    Given a coordinator
      """
      Only PW_Coordinator assigned; no report may use a field that permission set hides
      """
    When the coordinator runs each report in the Portwood Retention Reports folder
    Then each report runs without an error and shows every column it was built with

  @card:RET-005 @api @ui @bulk
  Scenario: Retention reports run with 2,000 volunteers
    Given a coordinator
    And 2,000 volunteers with Volunteer Status, Lapse Risk, Reliability Score, and Assignments
    When the coordinator runs each report in the Portwood Retention Reports folder and opens the Retention dashboard
    Then every report finishes inside the standard report limits
    And each dashboard chart shows the same numbers as its source report
