@module:chp
Feature: Chapters
  Branches, sites, and affiliates. Programs, events, and volunteers belong to a chapter. Chapter
  coordinators see their own chapter while national staff see all, and volunteers can follow
  several chapters.

  # ---------------------------------------------------------------------------------------------
  # CHP-001 Chapters service
  # ---------------------------------------------------------------------------------------------

  @card:CHP-001 @api @op:Chapters.saveChapter
  Scenario: Save a chapter and its coordinators, and keep its sharing group in step
    Given an admin
    And Portwood Settings has Chapters On checked
    And an active Salesforce user "Casey Nguyen" with the ChapterCoordinator permission set group
    When the admin saves a chapter "River City Chapter" in region "East" with Casey as coordinator
      """
      draft = { name: "River City Chapter", region: "East", coordinatorUserId: <Casey> }
      Chapter = PW_Chapter__c (Name, PW_Region__c, PW_Coordinator__c, PW_Active__c)
      Sharing group = Group (Type Regular) with GroupMember rows
      """
    Then a Chapter "River City Chapter" exists with Region "East" and Chapter Coordinator Casey
    And a public group for the chapter exists whose only member is Casey
    And the answer has name "River City Chapter", region "East", and coordinatorName "Casey Nguyen"
    And the call stays within 4 SOQL queries and 3 DML statements

  @card:CHP-001 @api @op:Chapters.saveChapter @negative
  Scenario: Save chapter is refused: Chapter coordinators must be active Salesforce users
    Given an admin
    And a Salesforce user "Dana Brooks" who is inactive
    When the admin saves a chapter "Lakeside Chapter" with Dana as coordinator
    Then the call is refused with "PW_Error_Chp_Not_Coordinator_User"
    And no Chapter "Lakeside Chapter" is created
    And no public group is created for it

  @card:CHP-001 @api @op:Chapters.saveChapter @negative
  Scenario: Save chapter is refused when the chapter has no name
    Given an admin
    And an active user "Casey Nguyen" with the ChapterCoordinator permission set group
    When the admin saves a chapter with a blank name and Casey as coordinator
    Then the call is refused with "PW_Error_Validation"
    And no Chapter is created

  @card:CHP-001 @api @op:Chapters.saveChapter @negative @security
  Scenario: A user with no Portwood permission set cannot save a chapter
    Given a user with none of the Admin, Coordinator, or ChapterCoordinator permission set groups
    And an active user "Casey Nguyen"
    When that user saves a chapter "Valley Chapter" with Casey as coordinator
    Then the call is refused with "PW_Error_Not_Authorized" before the service runs
    And no Chapter "Valley Chapter" is created
    And no public group is created or changed

  @card:CHP-001 @api @op:Chapters.listChapters
  Scenario: Chapters with their scorecards
    Given a coordinator
    And a Chapter "North Chapter" coordinated by "Casey Nguyen"
    And 3 volunteers whose Chapter is "North Chapter"
    And 2 Programs whose Chapter is "North Chapter"
    And this year those volunteers have Assignments with Hours Status "Approved" totaling 25 hours
    And one Shift this year in a North Chapter program with People Needed 10 and 8 people Confirmed or Completed
    And a Chapter "Lakeside Chapter" with no volunteers or programs
    When the coordinator lists chapters for this year
    Then the "North Chapter" row has coordinatorName "Casey Nguyen", volunteers 3, programs 2, hoursThisYear 25, and fillRate 0.80
    And the "Lakeside Chapter" row has volunteers 0, programs 0, and hoursThisYear 0
    And the call stays within 6 SOQL queries and 0 DML statements

  @card:CHP-001 @api @op:Chapters.listChapters @negative
  Scenario: Listing chapters is refused when the range ends before it starts
    Given a coordinator
    When the coordinator lists chapters from 10 days from today to today
    Then the call is refused with "PW_Error_Validation"

  @card:CHP-001 @api @op:Chapters.assignToChapter
  Scenario: Put programs or volunteers into a chapter
    Given a coordinator
    And a Chapter "River City Chapter" coordinated by "Casey Nguyen"
    And a Program "Youth Tutoring" with an Event "Spring 5K", and a volunteer "Ana Ruiz", none in a chapter
    When the coordinator puts the Program and Ana into "River City Chapter"
      """
      request = { chapterId: <River City>, recordIds: [<Youth Tutoring>, <Ana>] }
      Program.PW_Chapter__c, Contact.PW_Chapter__c
      """
    Then the Program and Ana's Contact each have Chapter "River City Chapter"
    And the Event "Spring 5K" is in "River City Chapter" through its Program
    And Chapters.shareChapterRecords shared the Program and Ana's Contact with the chapter's public group
    And the answer has 2 results, each with success true and the record's Id
    And the call stays within 5 SOQL queries and 6 DML statements

  @card:CHP-001 @api @op:Chapters.assignToChapter @negative
  Scenario: Assign to chapter is refused: Only programs and volunteers can belong to a chapter. Events follow their program
    Given a coordinator
    And a Chapter "River City Chapter"
    And an Account "Acme Logistics", a Shift "Saturday Food Sort", and an Event "Spring 5K"
    When the coordinator puts the Account, the Shift, and the Event into "River City Chapter"
    Then the call is refused with "PW_Error_Chp_Wrong_Object"
    And the Account, the Shift, and the Event are unchanged

  @card:CHP-001 @api @op:Chapters.assignToChapter @negative
  Scenario: Putting more than 200 records into a chapter at once is refused
    Given a coordinator
    And a Chapter "River City Chapter"
    And 201 volunteers made by the factory
    When the coordinator puts all 201 into "River City Chapter"
    Then the call is refused with "PW_Error_Too_Many"
    And no volunteer's Chapter changes

  @card:CHP-005 @api @op:Chapters.recalculateSharing @system
  Scenario: Keep each chapter's public group membership in step with its Chapter Coordinator
    Given a Chapter "River City Chapter" whose public group has member "Casey Nguyen"
    And the chapter's Chapter Coordinator was changed straight on the record to "Dana Brooks"
    When the sharing for "River City Chapter" is recalculated
    Then the chapter's public group has Dana as its only member
    And Casey is no longer in the group
    And the answer is 1, the number of chapters brought in step
    And the call stays within 5 SOQL queries and 3 DML statements

  @card:CHP-005 @api @op:Chapters.recalculateSharing @system @bulk
  Scenario: Recalculate sharing for 200 chapters in one call
    Given 200 Chapters made by the factory, each with a different active coordinator, and public groups that are out of step
    When the sharing for all 200 chapters is recalculated in one call
    Then each chapter's public group has exactly its coordinator as member
    And the answer is 200
    And the call stays within 5 SOQL queries, 3 DML statements, and 3000 ms of CPU

  @card:CHP-005 @api @op:Chapters.recalculateSharing @system @negative
  Scenario: Recalculating sharing for more than 200 chapters at once is refused
    Given 201 Chapters made by the factory
    When the sharing for all 201 chapters is recalculated in one call
    Then the call is refused with "PW_Error_Too_Many"

  @card:CHP-005 @api @op:Chapters.shareChapterRecords @system
  Scenario: Share records in a chapter with the chapter's group, and take back old shares
    Given Chapters "River City Chapter" coordinated by "Casey Nguyen" and "North Chapter" coordinated by "Dana Brooks", each with its public group
    And a Program "Youth Tutoring", a volunteer "Ana Ruiz", and a Time Entry for Ana, all with Chapter "River City Chapter"
    And a PW_Chapter_Member__c share of "Youth Tutoring" with North Chapter's group, left from before
    When the chapter records are shared for those three records
      """
      Program share = PW_Program__Share (ParentId, UserOrGroupId, AccessLevel Edit, RowCause PW_Chapter_Member__c)
      Contact share = ContactShare (ContactId, UserOrGroupId, ContactAccessLevel Edit, RowCause Manual)
      """
    Then River City Chapter's group has an Edit share of the Program, Ana's Contact, and the Time Entry
    And the old share of "Youth Tutoring" with North Chapter's group is gone
    And the answer counts the shares written and removed
    And the call stays within 8 SOQL queries and 2 DML statements

  @card:CHP-005 @api @op:Chapters.shareChapterRecords @system @bulk
  Scenario: Share 200 records in one call
    Given a Chapter "River City Chapter" with its public group
    And 200 volunteers made by the factory with Chapter "River City Chapter"
    When the chapter records are shared for all 200 in one call
    Then each volunteer's Contact has one Manual share with the chapter's group
    And the call stays within 8 SOQL queries, 2 DML statements, and 3000 ms of CPU

  @card:CHP-005 @api @op:Chapters.shareChapterRecords @system @negative
  Scenario: Sharing a record that cannot belong to a chapter is refused
    Given an Account "Acme Logistics"
    When the chapter records are shared for the Account
    Then the call is refused with "PW_Error_Chp_Wrong_Object"
    And no share is written

  @card:CHP-001 @api @op:Chapters.saveChapter @op:Chapters.listChapters @op:Chapters.followChapters @negative
  Scenario: Chapter operations answer Feature Off while chapters are off
    Given Portwood Settings has Chapters On cleared
    And an admin, and a volunteer "Ana Ruiz" signed in to the portal
    When the admin saves a chapter, the admin lists chapters, and Ana follows a chapter
    Then each call is refused with "PW_Error_Feature_Off"
    And listing public chapters answers an empty list
    And no Chapter or Chapter Follow changes

  @card:CHP-001 @api @op:Chapters.listPublicChapters @public
  Scenario: Chapters anyone can see and follow
    Given no session
    And active Chapters "North Chapter" (region "West") and "River City Chapter" (region "East"), each with a Chapter Email and Chapter Phone
    And a Chapter "Old Town Chapter" that is not Active
    When someone lists the public chapters
    Then the answer lists "North Chapter" and "River City Chapter" with their chapterId, name, and region
    And "Old Town Chapter" is not in the answer
    And no answer row holds an email, a phone, or a coordinator
    And the call stays within 1 SOQL query and 0 DML statements

  @card:CHP-001 @api @op:Chapters.listMyChapters @guest
  Scenario: The chapters the signed-in volunteer follows
    Given a volunteer "Ana Ruiz" with Chapter Follow records for "North Chapter" and "River City Chapter"
    And a volunteer "Ben Cole" with a Chapter Follow for "Lakeside Chapter"
    And Ana is signed in to the portal
    When Ana lists the chapters she follows
    Then the answer lists "North Chapter" and "River City Chapter"
    And "Lakeside Chapter" is not in the answer

  @card:CHP-001 @api @op:Chapters.followChapters @guest
  Scenario: Replace the set of chapters the signed-in volunteer follows
    Given active Chapters "North Chapter", "River City Chapter", and "Lakeside Chapter"
    And a volunteer "Ana Ruiz" with a Chapter Follow for "North Chapter"
    And Ana is signed in to the portal
    When Ana sets the chapters she follows to "River City Chapter" and "Lakeside Chapter"
      """
      chapterIds = [<River City>, <Lakeside>]
      Chapter Follow = PW_Chapter_Follow__c (PW_Chapter__c, PW_Contact__c)
      """
    Then Ana has Chapter Follow records for "River City Chapter" and "Lakeside Chapter" only
    And her Chapter Follow for "North Chapter" is gone
    And the answer lists "River City Chapter" and "Lakeside Chapter"
    And the call stays within 2 SOQL queries and 2 DML statements

  @card:CHP-001 @api @op:Chapters.followChapters @guest @negative @security
  Scenario: Following is refused for an Id that is not a chapter
    Given a volunteer "Ana Ruiz" with a Chapter Follow for "North Chapter"
    And another volunteer "Ben Cole"
    And Ana is signed in to the portal
    When Ana sets the chapters she follows to Ben's Contact Id
    Then the call is refused with "PW_Error_Validation" and status 400
    And Ana still follows "North Chapter" only

  @card:CHP-001 @api @op:Chapters.followChapters @guest @negative
  Scenario: Following more than 20 chapters at once is refused
    Given 21 active Chapters made by the factory
    And a volunteer "Ana Ruiz" is signed in to the portal
    When Ana sets the chapters she follows to all 21
    Then the call is refused with "PW_Error_Validation" and status 400
    And Ana has no new Chapter Follow records

  @card:CHP-001 @api @op:Chapters.followChapters @guest @bulk
  Scenario: Follow 20 chapters in one call
    Given 20 active Chapters made by the factory
    And a volunteer "Ana Ruiz" with Chapter Follow records for 5 other chapters
    And Ana is signed in to the portal
    When Ana sets the chapters she follows to all 20
    Then Ana has exactly 20 Chapter Follow records, one for each of those chapters
    And the call stays within 2 SOQL queries, 2 DML statements, and 300 ms of CPU

  @card:CHP-001 @api @op:Chapters.listMyChapters @op:Chapters.followChapters @guest @negative @security
  Scenario: Chapters core refuses a missing, expired, or forged session
    Given a volunteer "Ana Ruiz" with a Chapter Follow for "North Chapter"
    And Ana has a portal session that has expired, one that was revoked, and one with only the kiosk scope
    When each of listMyChapters and followChapters is called with each of these sessions
      | session                          |
      | none                             |
      | blank                            |
      | Ana's expired session            |
      | Ana's revoked session            |
      | a forged session key             |
      | a session without the self scope |
    Then every call is refused with "PW_Error_Not_Authorized" and status 401
    And no query runs before the refusal
    And Ana still follows "North Chapter" only

  # ---------------------------------------------------------------------------------------------
  # CHP-002 Set up chapters (Console screen)
  # ---------------------------------------------------------------------------------------------

  @card:CHP-002 @api @ui @op:Chapters.saveChapter @op:Chapters.assignToChapter
  Scenario: An admin adds a chapter and assigns two programs
    Given an admin in the Console
    And Portwood Settings has Chapters On checked
    And an active user "Casey Nguyen" with the ChapterCoordinator permission set group
    And Programs "Youth Tutoring" and "Food Bank" in no chapter
    When the admin opens Chapters, clicks New Chapter, names it "River City Chapter", picks Casey as coordinator, assigns both programs, and clicks Publish on the review step
    Then a Chapter "River City Chapter" with Chapter Coordinator Casey exists
    And both Programs have Chapter "River City Chapter"
    And the Chapters list shows "River City Chapter" with 2 programs

  @card:CHP-002 @api @ui @op:Chapters.listChapters @security
  Scenario: A chapter coordinator sees only their chapter
    Given Chapters "River City Chapter", coordinated by "Casey Nguyen", and "North Chapter", coordinated by someone else
    And Casey is a Console user with the ChapterCoordinator permission set group only
    And the org's Contact org-wide default is Private, as the Chapters step of Set up Portwood asks
    And each chapter has 3 volunteers
    When Casey opens Chapters
    Then the list shows "River City Chapter" with 3 volunteers
    And "North Chapter" is not on the list
    And none of North Chapter's volunteers can be opened by Casey

  @card:CHP-002 @api @ui @op:Chapters.assignToChapter @security
  Scenario: Moving a program to a chapter shares it with that chapter
    Given an admin in the Console
    And a Chapter "River City Chapter" coordinated by "Casey Nguyen"
    And a Program "Youth Tutoring" in "North Chapter", which Casey cannot edit
    When the admin assigns "Youth Tutoring" to "River City Chapter" on the Chapters screen
    Then the Program has Chapter "River City Chapter"
    And Casey can now open and edit "Youth Tutoring"

  @card:CHP-002 @api @ui @op:Chapters.saveChapter @negative
  Scenario: The chapters screen explains an inactive coordinator
    Given an admin in the Console
    And a user "Dana Brooks" who is inactive
    When the admin makes a new chapter with Dana as coordinator and clicks the blue button
    Then the step shows the message for "PW_Error_Chp_Not_Coordinator_User" in plain words
    And no Chapter is created

  @card:CHP-002 @ui @a11y
  Scenario: The chapters screen works by keyboard alone
    Given an admin in the Console with 200 Chapters made by the factory
    When the admin makes a chapter and assigns a program using only the keyboard
    Then every control is reached with Tab and shows a visible focus ring
    And the list of 200 chapters is paged and sortable
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------------------------
  # CHP-003 Follow chapters near you (portal page)
  # ---------------------------------------------------------------------------------------------

  @card:CHP-003 @api @ui @op:Chapters.listPublicChapters @op:Chapters.listMyChapters @op:Chapters.followChapters @guest
  Scenario: A volunteer follows two chapters
    Given active Chapters "North Chapter", "River City Chapter", and "Lakeside Chapter"
    And a volunteer "Ana Ruiz" who follows no chapter
    And Ana is signed in to the portal
    When Ana clicks Chapters, checks "River City Chapter" and "Lakeside Chapter", and clicks Save
    Then the page shows both chapters as followed
    And Ana has Chapter Follow records for those two chapters

  @card:CHP-003 @api @ui @op:Chapters.followChapters @op:Matching.recommendShifts @guest
  Scenario: Shift picks show only followed chapters
    Given a volunteer "Ana Ruiz" whose Chapter is "North Chapter" and who follows "River City Chapter"
    And open Shifts this week in programs of "North Chapter", "River City Chapter", and "Lakeside Chapter", all fitting Ana's availability
    And Ana is signed in to the portal
    When Ana opens the shifts picked for her
    Then she sees the North Chapter and River City Chapter shifts
    And no Lakeside Chapter shift is shown

  @card:CHP-003 @api @ui @op:Chapters.listPublicChapters @public
  Scenario: A guest can see the chapter list
    Given no session is stored in the browser
    And active Chapters "North Chapter" and "River City Chapter"
    When a guest opens the Chapters page
    Then the page lists both chapters with their names and regions
    And the request sent no session field
    And following a chapter asks the guest to sign in first

  @card:CHP-003 @ui @guest @negative @security
  Scenario: The follow chapters page sends a person with no session to Sign in to save
    Given no session is stored in the browser
    When a guest checks a chapter and clicks Save
    Then the Sign in page shows
    And followChapters is not called
    And when a later call answers 401, the stored session is cleared and Sign in shows
    And the session never appears in a URL or a log line

  @card:CHP-003 @ui @guest @a11y
  Scenario: The follow chapters page works by keyboard, on a small phone, and zoomed in
    Given 200 active Chapters made by the factory
    And a volunteer "Ana Ruiz" is signed in to the portal
    When Ana follows a chapter using only the keyboard, at 320 px wide and at 200% zoom
    Then every control is reached with Tab and shows a visible focus ring
    And the list of 200 chapters is paged and needs no sideways scrolling
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------------------------
  # CHP-004 Move a record to a chapter (LWC quick action)
  # ---------------------------------------------------------------------------------------------

  @card:CHP-004 @api @ui @op:Chapters.assignToChapter
  Scenario: A program moves to a chapter
    Given a coordinator
    And a Program "Youth Tutoring" in "North Chapter"
    And a Chapter "River City Chapter"
    When the coordinator opens the Program, clicks Move to chapter, picks "River City Chapter", and clicks Save
    Then the Program has Chapter "River City Chapter"
    And the page shows a success message naming the chapter

  @card:CHP-004 @api @ui @op:Chapters.assignToChapter @security
  Scenario: A chapter coordinator then sees it
    Given a Chapter "River City Chapter" coordinated by "Casey Nguyen", a user with the ChapterCoordinator permission set group only
    And the org's Contact org-wide default is Private, as the Chapters step of Set up Portwood asks
    And a volunteer "Ana Ruiz" in "North Chapter", whom Casey cannot open
    When a coordinator opens Ana's Contact, clicks Move to chapter, and picks "River City Chapter"
    Then Ana's Contact has Chapter "River City Chapter"
    And Casey can now open Ana's Contact

  @card:CHP-004 @api @ui @op:Chapters.assignToChapter @bulk
  Scenario: Moving many at once works from a list view
    Given a coordinator
    And a Chapter "River City Chapter"
    And 200 volunteers made by the factory, none in a chapter
    When the coordinator selects all 200 in the Volunteers list view, clicks Move to chapter, picks "River City Chapter", and clicks Save
    Then all 200 Contacts have Chapter "River City Chapter"
    And the action reports 200 moved and none failed
    And the one call stays within 1 SOQL query and 3 DML statements

  @card:CHP-004 @ui @negative
  Scenario: The move to chapter action explains a record that cannot belong to a chapter
    Given a coordinator
    And the assignToChapter call answers "PW_Error_Chp_Wrong_Object"
    When the coordinator saves the Move to chapter action
    Then the action shows the message for "PW_Error_Chp_Wrong_Object" in plain words
    And the action stays open so the coordinator can cancel

  @card:CHP-004 @ui @a11y
  Scenario: The move to chapter action works by keyboard alone
    Given a coordinator on a Program record
    When the coordinator moves it to a chapter using only the keyboard
    Then every control is reached with Tab and shows a visible focus ring
    And the Jest accessibility check finds no violations

  # ---------------------------------------------------------------------------------------------
  # CHP-007 Chapters service: chapter staff and the all-staff group (sharing option A)
  # ---------------------------------------------------------------------------------------------

  @card:CHP-007 @api @op:Chapters.recalculateSharing @system @security
  Scenario: A chapter's staff join the chapter's group
    Given a Chapter "North Chapter" coordinated by "Nia Park", with its public group
    And coordinators "Kim Diaz" and "Lee Moss" and a shift lead "Sam Ortiz" on North Chapter's Chapter Staff list
      """
      PW_Chapter_Staff__c (PW_Chapter__c, PW_User__c)
      """
    When the sharing for "North Chapter" is recalculated
    Then North Chapter's group has exactly Nia, Kim, Lee, and Sam as members
    And when Lee's Chapter Staff record is deleted, Lee leaves the group in the job that change queues

  @card:CHP-007 @api @op:Chapters.recalculateSharing @system @security
  Scenario: The all-staff group follows the staff permission set groups
    Given users "Kim Diaz" with PW_Coordinator, "Sam Ortiz" with PW_Shift_Lead, "Eve Long" with PW_Event_Staff, and "Nia Park" with only PW_Chapter_Coordinator
    When the sharing is recalculated
    Then the group PW_All_Staff has Kim, Sam, and Eve as members, and not Nia
    And when Sam's PW_Shift_Lead group is removed, Sam leaves PW_All_Staff at the next run

  @card:CHP-007 @api @op:Chapters.shareChapterRecords @system @security
  Scenario: A record with no chapter is shared with all staff until it has one
    Given Chapters is on, and a Program "Food Rescue" with no Chapter
    When the chapter records are shared for "Food Rescue"
      """
      Program share = PW_Program__Share (ParentId, UserOrGroupId PW_All_Staff, AccessLevel Edit, RowCause PW_All_Staff__c)
      """
    Then "Food Rescue" has an Edit share with PW_All_Staff
    And when "Food Rescue" moves to "North Chapter" and is shared again, the PW_All_Staff share is gone and North Chapter's group has an Edit share

  @card:CHP-007 @api @op:Chapters.shareChapterRecords @system
  Scenario: With Chapters off, every record is shared with all staff
    Given Chapters is off, and a Program "Food Rescue" and a Time Entry with Chapter "North Chapter" from before
    When the chapter records are shared for both
    Then each has an Edit share with PW_All_Staff, reason PW_All_Staff__c
    And the call is not refused with "PW_Error_Feature_Off"

  @card:CHP-007 @api @op:Chapters.recalculateSharing @system @bulk
  Scenario: Keep 200 chapters' staff in step in one call
    Given 200 Chapters made by the factory, each with a coordinator and 5 Chapter Staff users, and groups that are out of step
    When the sharing for all 200 chapters is recalculated in one call
    Then each chapter's group has exactly its coordinator and its 5 staff
    And the call stays within 5 SOQL queries, 3 DML statements, and 3000 ms of CPU

  # ---------------------------------------------------------------------------------------------
  # CHP-008 Chapters sharing: share volunteers through their Account (A15)
  # ---------------------------------------------------------------------------------------------

  @card:CHP-008 @api @op:Chapters.shareChapterRecords @system @security
  Scenario: Volunteers are shared with all staff and their chapter through a Contact share
    Given the org's Account and Contact sharing are Private
    And Chapters is on, and volunteers "Ana Ruiz" with Chapter "River City Chapter" and "Ben Ortiz" with no Chapter, each with a household Account
    When the chapter records are shared for Ana and Ben
      """
      Contact share = ContactShare (ContactId, UserOrGroupId, ContactAccessLevel Edit, RowCause Manual)
      """
    Then Ana's Contact has an Edit share with PW_All_Staff and one with River City Chapter's group
    And Ben's Contact has an Edit share with PW_All_Staff only
    And a user with only PW_Coordinator can read and edit both, and a user with only PW_Chapter_Coordinator for River City Chapter can read Ana and not Ben

  @card:CHP-008 @api @op:Chapters.shareChapterRecords @system @security
  Scenario: When Contact sharing follows the Account, volunteers are shared through their household Account
    Given the org's Account sharing is Private and its Contact sharing is Controlled by Parent
    And a volunteer "Ana Ruiz" with Chapter "River City Chapter" in Account "Ruiz Household" (Household checked)
    And a volunteer "Cy Lane" in company Account "Acme Logistics" with another Contact "Dee Moss" who is not a volunteer
    When the chapter records are shared for Ana and Cy
      """
      Account share = AccountShare (AccountId, UserOrGroupId, AccountAccessLevel, OpportunityAccessLevel None, CaseAccessLevel None, RowCause Manual)
      """
    Then "Ruiz Household" has an Edit share with PW_All_Staff and one with River City Chapter's group, and no ContactShare is written
    And "Acme Logistics" has a Read share with PW_All_Staff, so staff can read Cy and Dee but edit neither
    And a user with only PW_Shift_Lead can edit Ana but not "Ruiz Household"

  @card:CHP-008 @api @op:Chapters.shareChapterRecords @system @negative
  Scenario: A volunteer with no Account gets no share until they have one
    Given the org's Contact sharing is Private, and Make Households is off
    And a volunteer "Eli Park" with no Account
    When the chapter records are shared for Eli
    Then no share is written for Eli and the call does not fail
    And when Eli gets a household Account and PW_ChapterSharingJob runs, Eli's Contact has an Edit share with PW_All_Staff

  @card:CHP-008 @api @op:Chapters.queueSharing @system
  Scenario: A new program is shared with staff in seconds, not at night
    Given Chapters is off, and a coordinator "Kim Diaz" and a coordinator "Lee Park", both in PW_All_Staff
    When "Kim Diaz" saves a new Program "Book Drive" and the service calls Chapters.queueSharing for it
    Then one PW_ChapterSharingQueue job is queued
    And when the job runs, "Book Drive" has an Edit share with PW_All_Staff and "Lee Park" can edit it

  @card:CHP-009 @api @op:Chapters.shareChapterRecords @system
  Scenario: Any coordinator can log entries on a metric another coordinator made
    Given Chapters is off, and coordinators "Kim Diaz" and "Lee Park", both in PW_All_Staff
    And "Kim Diaz" saved an Impact Metric "Meals Served" with no Program, and the queued sharing job ran
      """
      Impact Metric = PW_Impact_Metric__c, Impact Entry = PW_Impact_Entry__c
      """
    When "Lee Park" logs an Impact Entry of 120 on "Meals Served"
    Then the entry is saved, and "Meals Served" has an Edit share with PW_All_Staff (reason PW_All_Staff__c)
    And with Chapters on, a metric whose Program is in chapter "North" is shared with North's group instead

  @card:CHP-010 @api @op:Chapters.shareChapterRecords @system
  Scenario: A safety officer decides a step on Screening Progress a coordinator made
    Given Chapters is off, a coordinator "Kim Diaz", and a safety officer "Sam Ortiz", both in PW_All_Staff
    And "Kim Diaz" put "Ana Ruiz" on "Mentor Screening", and the queued sharing job ran
      """
      Screening Progress = PW_Volunteer_Screening__c, reason PW_All_Staff__c
      """
    When "Sam Ortiz" passes Ana's "Background check" step
    Then the step is Passed, though "Kim Diaz" owns the record

  @card:CHP-010 @api @op:Chapters.shareChapterRecords @system @security
  Scenario: A Chapter Coordinator sees the screenings of their own chapter only
    Given Chapters is on, with chapters "North" and "South", and "Nia Hall" the Chapter Coordinator of North
    And "Ana Ruiz" of North and "Ben Cole" of South are on "Mentor Screening", made by a coordinator
    When the sharing job has run and "Nia Hall" opens the Screening Board
    Then she sees Ana and can decide her steps
    And she does not see Ben

  @card:CHP-010 @api @op:Chapters.queueSharing @guest @system
  Scenario: A reference answered on the public form is shared with staff
    Given a coordinator asked "Pat Lee" for a reference for "Ana Ruiz"
    When Pat answers on the public reference form, saved as the site guest
    Then the Reference is queued for sharing, or shared by the nightly run when the guest cannot queue it
    And a second coordinator can read Pat's answers

  @card:CHP-010 @api @op:Chapters.queueSharing @bulk
  Scenario: Save 200 Screening Progress records and they are shared in one queued job
    Given a coordinator and 200 volunteers
    When the coordinator puts all 200 on "Mentor Screening" in one call
    Then one PW_ChapterSharingQueue job is queued for them
    And when it runs, every record has a PW_All_Staff share

  @card:CHP-011 @api @op:Chapters.shareChapterRecords @system
  Scenario: Any coordinator can change an intake form another coordinator made
    Given coordinators "Kim Diaz" and "Lee Park", both in PW_All_Staff
    And "Kim Diaz" made the intake form "Food Bank Volunteers", and the queued sharing job ran
    When "Lee Park" renames it "Food Bank Helpers"
    Then the form is saved with the new name

  @card:CHP-011 @api @op:Chapters.shareChapterRecords @system @security
  Scenario: A Chapter Coordinator reads the staff notes of their own chapter's volunteers
    Given Chapters is on, and "Nia Hall" the Chapter Coordinator of North
    And a coordinator wrote a staff note on "Ana Ruiz" of North and one on "Ben Cole" of South
    When the sharing job has run and "Nia Hall" opens the notes
    Then she reads Ana's note and not Ben's

  @card:CHP-011 @api @op:Chapters.shareChapterRecords @system
  Scenario: A coordinator decides a swap a volunteer asked for in the portal
    Given "Ana Ruiz" offered her Saturday booking for a swap in the portal
    When the queued sharing job has run and a coordinator approves the swap
    Then the swap is saved as approved

  @card:CHP-011 @api @op:Chapters.queueSharing @bulk
  Scenario: Save 200 Volunteer Skills and they are shared in one queued job
    Given 200 volunteers who each add a skill in one import
    Then one PW_ChapterSharingQueue job is queued for the 200 Volunteer Skills
    And when it runs, each has a share with its Person's chapter group or PW_All_Staff

  @card:CHP-012 @api @op:Chapters.shareChapterRecords @system
  Scenario: Any coordinator can change a waiver template another coordinator made
    Given coordinators "Kim Diaz" and "Lee Park", both in PW_All_Staff, and a Chapter Coordinator "Nia Hall"
    And "Kim Diaz" made the waiver template "Youth Waiver", and the queued sharing job ran
    When "Lee Park" edits its text
    Then the template is saved
    And "Nia Hall" can read it but cannot change it

  @card:CHP-012 @api @op:Chapters.queueSharing @bulk
  Scenario: Save 200 tags and they are shared in one queued job
    Given a coordinator who adds 200 tags in one call
    Then one PW_ChapterSharingQueue job is queued for them
    And when it runs, each tag has a PW_All_Staff share

  # ---------------------------------------------------------------------------------------------
  # CHP-013 Chapters service: who sees every chapter (A29)
  # ---------------------------------------------------------------------------------------------

  @card:CHP-013 @api @op:Chapters.listChapters @security
  Scenario: Who sees every chapter follows the all-staff rule
    Given Portwood Settings has Chapters On checked
    And Chapters "North Chapter", coordinated by "Kim Oduya", and "Lakeside Chapter", coordinated by someone else
    And Kim is a Console user with the PW_Chapter_Coordinator permission set group only
    And "Sam Diaz" is a Console user with the PW_Coordinator permission set group
    When Kim and Sam each list chapters for this year
    Then Kim's list has only "North Chapter"
    And Sam's list has "North Chapter" and "Lakeside Chapter"
