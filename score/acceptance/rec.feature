@module:rec
Feature: Recognition
  Thanks volunteers for their time: hour and shift milestones, badges for a first shift and for
  service anniversaries, certificates made through the document provider, each volunteer's own
  badges page, and a leaderboard that shows only the people who chose to be on it.

  # ---------------------------------------------------------------------------------------------
  # REC-001 Recognition service: awards
  # ---------------------------------------------------------------------------------------------

  @card:REC-001 @api @op:Recognition.evaluateAwards @system
  Scenario: Give any milestones and badges volunteers have newly earned (after hours approval, and nightly for anniversaries)
    Given these milestones exist:
      | Milestone Name | Type  | Reached At | Badge        | Active |
      | 50 Hours       | Hours | 50         | Half Century | true   |
      | 100 Hours      | Hours | 100        | Century      | true   |
      | One Year       | Years | 1          | One Year     | true   |
    And the milestones and badges are these records
      """
      Milestone = PW_Milestone__c (Name, PW_Milestone_Type__c, PW_Threshold__c, PW_Badge__c -> PW_Badge__c by Name, PW_Active__c)
      Badge = PW_Badge__c (Name, PW_Active__c = true)
      """
    And a volunteer "Ana Ruiz" with Volunteer Since one year ago today
    And Ana already has the "50 Hours" milestone, reached 2 months ago
    And Hours.getHoursTotals answers 104 approved hours and 12 completed shifts for Ana
    When the system evaluates awards for Ana
    Then Ana has a Volunteer Milestone for "100 Hours" with Reached On today and Thanked true
    And Ana has a Volunteer Milestone for "One Year" with Reached On today
    And Ana has a Volunteer Badge "Century" and a Volunteer Badge "One Year", each with Earned On today
      """
      Volunteer Milestone = PW_Volunteer_Milestone__c (PW_Contact__c, PW_Milestone__c, PW_Reached_On__c, PW_Notified__c)
      Volunteer Badge = PW_Volunteer_Badge__c (PW_Contact__c, PW_Badge__c, PW_Earned_On__c)
      """
    And Ana still has exactly one Volunteer Milestone for "50 Hours"
    And the answer has one AwardResult for Ana listing the "100 Hours" and "One Year" milestones and the "Century" and "One Year" badges
    And a "Milestone reached" email (PW_Milestone_Reached) is queued for Ana for each new milestone

  @card:REC-001 @api @op:Recognition.evaluateAwards @system
  Scenario: An award pass never gives the same milestone twice
    Given a milestone "100 Hours" of Type "Hours" Reached At 100 with Badge "Century"
    And a volunteer "Ana Ruiz" who already has the "100 Hours" milestone and the "Century" badge
    And Hours.getHoursTotals answers 130 approved hours for Ana
    When the system evaluates awards for Ana again
    Then Ana still has exactly one Volunteer Milestone for "100 Hours" and one Volunteer Badge "Century"
    And the answer has an AwardResult for Ana with no milestones and no badges
    And no email is queued for Ana

  @card:REC-001 @api @op:Recognition.evaluateAwards @system @negative
  Scenario: Evaluate awards is refused for more than 200 people
    Given 201 volunteers
    When the system evaluates awards for all 201 volunteers in one call
    Then the call is refused with "PW_Error_Too_Many"
    And no Volunteer Milestone or Volunteer Badge is created

  @card:REC-001 @api @op:Recognition.evaluateAwards @system @bulk
  Scenario: Evaluate awards for 200 volunteers in one call
    Given a milestone "100 Hours" of Type "Hours" Reached At 100 with Badge "Century"
    And 200 volunteers, each with 120 approved hours from Hours.getHoursTotals and no milestones yet
    When the system evaluates awards for all 200 volunteers in one call
    Then each of the 200 volunteers has one Volunteer Milestone for "100 Hours" and one Volunteer Badge "Century"
    And 200 "Milestone reached" email (PW_Milestone_Reached)s are queued
    And the call stays within 6 SOQL queries, 3 DML statements, and 3000 ms of CPU

  @card:REC-001 @api @op:Recognition.evaluateAwards @system @bulk
  Scenario: The nightly recognition job gives anniversary badges to 200 volunteers
    Given a milestone "Five Years" of Type "Years" Reached At 5 with Badge "Five Years"
    And 200 volunteers whose Volunteer Since is exactly five years ago today
      """
      Contact.PW_Volunteer_Since__c = today - 5 years
      Job = PW_RecognitionJob (nightly 03:00, batch size 200), registered in the job catalog
      """
    When PW_RecognitionJob runs one batch of 200 volunteers
    Then each of the 200 volunteers has a Volunteer Badge "Five Years" with Earned On today
    And the batch stays within the budget of Recognition.evaluateAwards: 6 SOQL queries, 3 DML statements, and 3000 ms of CPU

  @card:REC-001 @api @op:Recognition.saveMilestone
  Scenario: Save a milestone
    Given a coordinator
    And a badge "Century" exists
    When the coordinator saves a milestone:
      """
      { "draft": { "name": "100 Hours", "thresholdHours": 100, "emailCertificate": true } }
      """
    Then a Milestone "100 Hours" exists with Type "Hours", Reached At 100, Email Certificate true, and Active true
      """
      Milestone = PW_Milestone__c (PW_Milestone_Type__c = Hours, PW_Threshold__c = 100, PW_Email_Award__c = true, PW_Active__c = true)
      """
    And the answer is a MilestoneView with name "100 Hours", thresholdHours 100, and a milestoneId for the new record

  @card:REC-001 @api @op:Recognition.saveMilestone
  Scenario: Save a milestone counted in shifts
    Given a coordinator
    When the coordinator saves a milestone:
      """
      { "draft": { "name": "25 Shifts", "thresholdShifts": 25, "emailCertificate": false } }
      """
    Then a Milestone "25 Shifts" exists with Type "Shifts", Reached At 25, and Email Certificate false

  @card:REC-001 @api @op:Recognition.saveMilestone @negative
  Scenario: Save milestone is refused: Set a number of hours, shifts, or years
    Given a coordinator
    When the coordinator saves a milestone:
      """
      { "draft": { "name": "Big Helper", "emailCertificate": false } }
      """
    Then the call is refused with "PW_Error_Rec_No_Threshold"
    And no Milestone is saved

  @card:REC-001 @api @op:Recognition.saveMilestone @negative
  Scenario: Save milestone is refused when the name is blank
    Given a coordinator
    When the coordinator saves a milestone:
      """
      { "draft": { "name": "", "thresholdHours": 10, "emailCertificate": false } }
      """
    Then the call is refused with "PW_Error_Validation"
    And no Milestone is saved

  @card:REC-001 @api @op:Recognition.saveMilestone @negative @security
  Scenario: Save milestone changes nothing for a user without a Portwood permission set
    Given a user with no Portwood permission set
      """
      None of PW_Admin, PW_Coordinator, PW_Chapter_Coordinator
      """
    When that user saves a milestone named "100 Hours" at 100 hours
    Then the call is refused
    And no Milestone is saved

  @card:REC-001 @api @op:Recognition.listMilestones
  Scenario: The org's milestones
    Given a coordinator
    And these milestones exist:
      | Milestone Name | Type   | Reached At | Active |
      | 10 Hours       | Hours  | 10         | true   |
      | 100 Hours      | Hours  | 100        | true   |
      | 25 Shifts      | Shifts | 25         | true   |
    When the coordinator lists the milestones
    Then the answer has 3 MilestoneViews
    And "10 Hours" and "100 Hours" carry thresholdHours 10 and 100, and "25 Shifts" carries thresholdShifts 25
    And no MilestoneView has a reachedOn date, because the list is not about one volunteer

  @card:REC-001 @api @op:Recognition.awardBadge
  Scenario: Staff give a badge by hand
    Given a coordinator
    And a badge "Food Rescue Hero"
    And volunteers "Ana Ruiz" and "Ben Cole"
    When the coordinator gives the "Food Rescue Hero" badge to Ana and Ben
    Then Ana and Ben each have a Volunteer Badge "Food Rescue Hero" with Earned On today and Given By the coordinator
      """
      Volunteer Badge = PW_Volunteer_Badge__c (PW_Badge__c, PW_Contact__c, PW_Earned_On__c, PW_Given_By__c = the running User)
      """
    And the answer has 2 RecordResults, both with success true and the new Volunteer Badge Id

  @card:REC-001 @api @op:Recognition.awardBadge @negative
  Scenario: Give badge is refused for a badge that no longer exists
    Given a coordinator
    And a volunteer "Ana Ruiz"
    And a badge "Old Badge" that was deleted
    When the coordinator gives the "Old Badge" badge to Ana
    Then the call is refused with "PW_Error_Not_Found"
    And Ana has no Volunteer Badge

  @card:REC-001 @api @op:Recognition.awardBadge @negative
  Scenario: One bad person does not stop a badge from reaching the others
    Given a coordinator
    And a badge "Food Rescue Hero"
    And a volunteer "Ana Ruiz" and a person "Gone Person" who was deleted
    When the coordinator gives the "Food Rescue Hero" badge to Ana and Gone Person
    Then Ana has a Volunteer Badge "Food Rescue Hero"
    And the answer has 2 RecordResults: Ana's with success true, and Gone Person's with success false and errorKey "PW_Error_Not_Found"

  @card:REC-001 @api @op:Recognition.awardBadge @bulk
  Scenario: Give a badge to 200 people in one call
    Given a coordinator
    And a badge "Food Rescue Hero"
    And 200 volunteers
    When the coordinator gives the "Food Rescue Hero" badge to all 200 volunteers
    Then each of the 200 volunteers has a Volunteer Badge "Food Rescue Hero"
    And the answer has 200 RecordResults with success true
    And the call stays within 2 SOQL queries, 1 DML statement, and 500 ms of CPU

  @card:REC-001 @api @op:Recognition.issueCertificates
  Scenario: Make milestone certificate PDFs through the document provider and email them
    Given a coordinator
    And a document provider is set up that turns a certificate into a one-page PDF
      """
      A test PW_DocumentProvider registered for the run (the DocGen bridge in a DocGen org)
      """
    And a milestone "100 Hours" with Email Certificate true
    And volunteers "Ana Ruiz" and "Ben Cole", who each reached "100 Hours" this week and have no certificate yet
    When the coordinator issues certificates for Ana's and Ben's Volunteer Milestones
    Then a PDF file is saved for each of them
      """
      ContentVersion, one per Volunteer Milestone; PW_Volunteer_Milestone__c.PW_Award_File_Id__c holds its Id
      """
    And each Volunteer Milestone's Certificate File ID points to its PDF
    And the answer has 2 FileLinks, each with a file name ending in ".pdf" and a download URL
    And a "Milestone certificate" email (PW_Milestone_Award_Pdf) is queued for Ana and for Ben, each related to their Volunteer Milestone

  @card:REC-001 @api @op:Recognition.issueCertificates @negative
  Scenario: Issue certificates is refused: Certificates need a document provider. Check Portwood Settings
    Given a coordinator
    And no document provider is set up
    And a volunteer "Ana Ruiz" who reached the "100 Hours" milestone this week
    When the coordinator issues certificates for Ana's Volunteer Milestone
    Then the call is refused with "PW_Error_Rec_No_Document_Provider"
    And no file is saved
    And no email is queued

  @card:REC-001 @api @op:Recognition.issueCertificates @negative
  Scenario: Issue certificates is refused for more than 200 milestones
    Given a coordinator
    And a document provider is set up
    And 201 Volunteer Milestones
    When the coordinator issues certificates for all 201 in one call
    Then the call is refused with "PW_Error_Too_Many"
    And no file is saved

  @card:REC-001 @api @op:Recognition.issueCertificates @bulk
  Scenario: Make 200 certificates in one call
    Given a coordinator
    And a document provider is set up
    And 200 volunteers who each reached the "100 Hours" milestone this week with no certificate
    When the coordinator issues certificates for all 200 Volunteer Milestones
    Then 200 PDF files are saved and each Volunteer Milestone's Certificate File ID is set
    And 200 "Milestone certificate" email (PW_Milestone_Award_Pdf)s are queued
    And the call stays within 3 SOQL queries, 3 DML statements, 8000 ms of CPU, and 8000 KB of heap

  # ---------------------------------------------------------------------------------------------
  # REC-002 Recognition service: views
  # ---------------------------------------------------------------------------------------------

  @card:REC-002 @api @op:Recognition.getRecognition
  Scenario: One volunteer's milestones and badges (Volunteer 360)
    Given a coordinator
    And milestones "50 Hours" at 50 hours, "100 Hours" at 100 hours, and "250 Hours" at 250 hours
    And a volunteer "Ana Ruiz" with Lifetime Hours 104
      """
      Contact.PW_Lifetime_Hours__c = 104
      """
    And Ana reached "50 Hours" 3 months ago and "100 Hours" last week
    And Ana earned the badges "Half Century" 3 months ago and "Century" last week
    When the coordinator opens Ana's recognition
    Then the answer is a RecognitionSummary for Ana
    And its milestones are "50 Hours" and "100 Hours", each with the date it was reached
    And its badges are "Half Century" and "Century", each with an iconKey and the date it was earned
    And nextMilestoneName is "250 Hours" and hoursToNext is 146

  @card:REC-002 @api @op:Recognition.getRecognition @negative
  Scenario: Recognition for a person who was deleted is refused
    Given a coordinator
    And a person "Gone Person" who was deleted
    When the coordinator opens Gone Person's recognition
    Then the call is refused with "PW_Error_Not_Found"

  @card:REC-002 @api @op:Recognition.getRecognition @negative @security
  Scenario: Recognition shows nothing to a user without a Portwood permission set
    Given a user with no Portwood permission set
    And a volunteer "Ana Ruiz" with the "Century" badge
    When that user opens Ana's recognition
    Then the call is refused with "PW_Error_Not_Found"
    And no milestone or badge of Ana's is in the answer

  @card:REC-002 @api @op:Recognition.getRecognition @bulk
  Scenario: Recognition for a volunteer with 200 awards stays inside its budget
    Given a coordinator
    And a volunteer "Ana Ruiz" with 100 Volunteer Milestones and 100 Volunteer Badges
    When the coordinator opens Ana's recognition
    Then the answer lists all 100 milestones and all 100 badges
    And the call stays within 4 SOQL queries, 0 DML statements, and 300 ms of CPU

  @card:REC-002 @api @op:Recognition.listRecentAwards
  Scenario: Milestones and badges given in the last few days
    Given a coordinator
    And a volunteer "Ana Ruiz" who reached "100 Hours" 2 days ago and earned "Century" 2 days ago
    And a volunteer "Ben Cole" who earned "First Shift" 10 days ago
    When the coordinator lists the awards from the last 7 days
    Then the answer has 2 RecentAwards, both for Ana: "100 Hours" and "Century", each awarded 2 days ago
    And Ben's "First Shift" badge is not in the answer
    And the "100 Hours" RecentAward has a certificate link only if a certificate was made

  @card:REC-002 @api @op:Recognition.listRecentAwards @negative
  Scenario: Recent awards is refused for zero days
    Given a coordinator
    When the coordinator lists the awards from the last 0 days
    Then the call is refused with "PW_Error_Validation"

  @card:REC-002 @api @op:Recognition.listReachedMilestones
  Scenario: Milestones reached in one year, for certificates
    Given a coordinator
    And volunteers "Ana Ruiz" and "Ben Cole" who each reached "100 Hours" this year, Ana with a certificate and Ben without
    And a volunteer "Dev Shah" who reached "100 Hours" last year
    When the coordinator lists the milestones reached this year without a certificate
      """
      { "query": { "year": <this year>, "withoutCertificateOnly": true } }
      """
    Then the answer has one ReachedMilestone, for Ben, with his Volunteer Milestone Id and no certificate
    And the same call with withoutCertificateOnly false answers Ana and Ben, and Ana's has a certificate link
    And Dev is in neither answer
    And the call stays within 3 SOQL queries, 0 DML statements, and 800 ms of CPU

  @card:REC-002 @api @op:Recognition.getMyRecognition @guest
  Scenario: The signed-in volunteer's milestones and badges (My Badges, My Dashboard)
    Given a volunteer "Ana Ruiz" with Lifetime Hours 60, the "50 Hours" milestone, and the "Half Century" badge
    And a volunteer "Ben Cole" with the "Century" badge
    And Ana is signed in to the portal
    When Ana opens her recognition in the portal
      """
      POST /services/apexrest/portwood/v1/recognition/getMyRecognition  { "session": "<Ana's session key>" }
      """
    Then the answer is a RecognitionSummary with contactId Ana
    And it lists the "50 Hours" milestone and the "Half Century" badge
    And it shows nothing of Ben's

  @card:REC-002 @api @op:Recognition.getLeaderboard @guest
  Scenario: The opt-in leaderboard; volunteers who chose Hidden never appear
    Given Portwood Settings has Leaderboard On true
      """
      PW_Settings__mdt.Default.PW_Leaderboard_Enabled__c = true
      """
    And these volunteers:
      | Name       | Hours This Year | Show on Leaderboard |
      | Ana Ruiz   | 40              | true                |
      | Ben Cole   | 75              | true                |
      | Cara Diaz  | 90              | false               |
      | Dev Shah   | 20              | true                |
    And those columns are these Contact fields
      """
      Hours This Year = Contact.PW_Hours_This_Year__c
      Show on Leaderboard = Contact.PW_Leaderboard_Opt_In__c
      """
    And Ana is signed in to the portal
    When Ana asks for the leaderboard for this year
    Then the answer has 3 entries, in this order: "Ben C." rank 1 with 75 hours, "Ana R." rank 2 with 40 hours, "Dev S." rank 3 with 20 hours
    And Ana's entry has isMe true and the others have isMe false
    And Cara does not appear, by name or by rank
    And no entry carries a full last name, an email address, or a record Id

  @card:REC-002 @api @op:Recognition.getLeaderboard @guest
  Scenario: The all-time leaderboard ranks by lifetime hours
    Given Portwood Settings has Leaderboard On true
    And volunteers "Ana Ruiz" with Lifetime Hours 300 and "Ben Cole" with Lifetime Hours 500, both shown on the leaderboard
    And Ana is signed in to the portal
    When Ana asks for the all-time leaderboard
    Then "Ben C." is rank 1 with 500 hours and "Ana R." is rank 2 with 300 hours

  @card:REC-002 @api @op:Recognition.getLeaderboard @guest @negative
  Scenario: The leaderboard is refused when the org turned it off
    Given Portwood Settings has Leaderboard On false
    And Ana is signed in to the portal
    When Ana asks for the leaderboard for this year
    Then the call is refused with "PW_Error_Feature_Off" with status 400

  @card:REC-002 @api @op:Recognition.setLeaderboardChoice @guest
  Scenario: The signed-in volunteer chooses to be shown on or hidden from the leaderboard
    Given a volunteer "Ana Ruiz" with Show on Leaderboard false
    And Ana is signed in to the portal
    When Ana chooses "Shown"
    Then the answer is "Shown"
    And Ana's Show on Leaderboard is true
      """
      Contact.PW_Leaderboard_Opt_In__c = true
      """

  @card:REC-002 @api @op:Recognition.setLeaderboardChoice @guest @negative @security
  Scenario: A volunteer cannot change someone else's leaderboard choice
    Given volunteers "Ana Ruiz" and "Ben Cole", both with Show on Leaderboard true
    And Ana is signed in to the portal
    When Ana sends the choice "Hidden" with Ben's Contact Id added to the request body
      """
      { "session": "<Ana's session key>", "choice": "Hidden", "contactId": "{Ben Cole}" }
      """
    Then the call is refused with status 400, because the body has a field the operation does not take
    And Ben's Show on Leaderboard is still true
    And Ana's Show on Leaderboard is still true

  @card:REC-002 @api @op:Recognition.getMyRecognition @op:Recognition.getLeaderboard @op:Recognition.setLeaderboardChoice @guest @negative @security
  Scenario: Recognition views refuses a missing, expired, or forged session
    Given a volunteer "Ana Ruiz" with Show on Leaderboard true
    And Portwood Settings has Leaderboard On true
    When each of these sessions calls getMyRecognition, getLeaderboard, and setLeaderboardChoice "Hidden":
      | session                                                    |
      | no session                                                 |
      | a blank session                                            |
      | an expired session for Ana                                 |
      | a revoked session for Ana                                  |
      | a forged session                                           |
      | a session for Ana without the self scope (a kiosk session) |
    Then every call is refused with "PW_Error_Not_Authorized" with status 401
    And no query runs after the session check
    And Ana's Show on Leaderboard is still true

  # ---------------------------------------------------------------------------------------------
  # REC-003 Thank volunteers with badges and milestones (Console screen)
  # ---------------------------------------------------------------------------------------------

  @card:REC-003 @api @ui @op:Recognition.listMilestones @op:Recognition.saveMilestone
  Scenario: A coordinator adds a 100-hour milestone
    Given a coordinator has the Console open on Recognition
      """
      {{org}}/lightning/n/PW_Console#/recognition
      """
    And the org has a "50 Hours" milestone and a badge "Century"
    When the coordinator clicks Milestones, adds "100 Hours" reached at 100 hours with the badge "Century" and Email certificate on, and saves
    Then the milestones list shows "50 Hours" and "100 Hours"
    And a Milestone "100 Hours" exists with Type "Hours", Reached At 100, Badge "Century", and Email Certificate true

  @card:REC-003 @api @ui @op:Recognition.saveMilestone @negative
  Scenario: A milestone with no number says what to fix
    Given a coordinator has the Console open on Recognition
    When the coordinator adds a milestone named "Big Helper" with no hours and no shifts, and saves
    Then the step shows the message for "PW_Error_Rec_No_Threshold"
    And no Milestone is saved

  @card:REC-003 @api @ui @op:Recognition.awardBadge @op:Recognition.listRecentAwards
  Scenario: A coordinator gives a badge to three people
    Given a coordinator has the Console open on Recognition
    And a badge "Food Rescue Hero"
    And volunteers "Ana Ruiz", "Ben Cole", and "Cara Diaz"
    When the coordinator clicks Give badge, picks "Food Rescue Hero", picks Ana, Ben, and Cara, and confirms
    Then the screen says the badge went to 3 people
    And the recent awards list shows "Food Rescue Hero" for Ana, Ben, and Cara, dated today
    And Ana, Ben, and Cara each have a Volunteer Badge "Food Rescue Hero" Given By the coordinator

  @card:REC-003 @api @ui @op:Recognition.listReachedMilestones @op:Recognition.issueCertificates
  Scenario: Certificates are made for this year
    Given a coordinator has the Console open on Recognition
    And a document provider is set up
    And volunteers "Ana Ruiz", "Ben Cole", and "Cara Diaz" who each reached "100 Hours" this year with no certificate
    And a volunteer "Dev Shah" who reached "100 Hours" last year
    When the coordinator clicks Certificates, picks this year, and confirms
    Then the screen says 3 certificates were made, with a download link for each
    And Ana, Ben, and Cara each have a Certificate File ID on their Volunteer Milestone
    And a "Milestone certificate" email (PW_Milestone_Award_Pdf) is queued for Ana, Ben, and Cara
    And Dev's Volunteer Milestone has no Certificate File ID

  @card:REC-003 @api @ui @op:Recognition.issueCertificates @negative
  Scenario: Certificates without a document provider say what to fix
    Given a coordinator has the Console open on Recognition
    And no document provider is set up
    And a volunteer "Ana Ruiz" who reached "100 Hours" this year
    When the coordinator clicks Certificates, picks this year, and confirms
    Then the step shows the message for "PW_Error_Rec_No_Document_Provider"
    And no file is saved

  @card:REC-003 @ui @op:Recognition.listMilestones @bulk
  Scenario: A list of 200 milestones stays usable
    Given a coordinator has the Console open on Recognition
    And the org has 200 milestones
    When the coordinator clicks Milestones
    Then the list shows the milestones a page at a time, sorted by Reached At
    And the coordinator can reach every page and every row with the keyboard alone

  @card:REC-003 @ui @a11y
  Scenario: The Recognition screen works with the keyboard alone
    Given a coordinator has the Console open on Recognition
    When the coordinator adds a milestone and gives a badge using only the keyboard
    Then every control is reachable with Tab and shows a visible focus ring
    And axe finds no WCAG 2.1 AA violations on the screen, the Give badge box, or the Certificates box

  # ---------------------------------------------------------------------------------------------
  # REC-004 See your badges and milestones (portal page)
  # ---------------------------------------------------------------------------------------------

  @card:REC-004 @api @ui @op:Recognition.getMyRecognition @guest
  Scenario: A volunteer sees their 50-hour badge
    Given milestones "50 Hours" at 50 hours with Badge "Half Century", and "100 Hours" at 100 hours
    And a volunteer "Ana Ruiz" with Lifetime Hours 58 who reached "50 Hours" on the first of this month and earned "Half Century" the same day
    And Ana is signed in to the portal
    When Ana clicks My badges
      """
      {{site}}/#/recognition
      """
    Then she sees the "Half Century" badge with the date she earned it
    And she sees the "50 Hours" milestone as reached
    And she sees that "100 Hours" is next, 42 hours away

  @card:REC-004 @api @ui @op:Recognition.getLeaderboard @op:Recognition.setLeaderboardChoice @guest
  Scenario: A volunteer hides themselves from the leaderboard
    Given Portwood Settings has Leaderboard On true
    And volunteers "Ana Ruiz" and "Ben Cole", both with Show on Leaderboard true
    And Ana is signed in to the portal
    And Ana has My badges open on the Leaderboard
    When Ana turns off Show me
    Then the switch shows Show me as off
    And Ana's Show on Leaderboard is false
    And the leaderboard no longer lists "Ana R."
    And Ben, signed in to the portal, no longer sees "Ana R." on the leaderboard

  @card:REC-004 @api @ui @op:Recognition.getMyRecognition @op:Recognition.getLeaderboard @guest
  Scenario: The leaderboard is hidden when the org turns it off
    Given Portwood Settings has Leaderboard On false
    And a volunteer "Ana Ruiz" with the "Half Century" badge
    And Ana is signed in to the portal
    When Ana clicks My badges
    Then she sees her badges and milestones
    And she sees no Leaderboard and no Show me switch
    And a direct call to getLeaderboard with her session is refused with "PW_Error_Feature_Off" with status 400

  @card:REC-004 @ui @guest @security
  Scenario: My badges sends a signed-out visitor to Sign in
    Given nobody is signed in to the portal
    When a visitor opens My badges
    Then the portal shows Sign in
    And no signed-in operation is called

  @card:REC-004 @ui @op:Recognition.getMyRecognition @guest @negative @security
  Scenario: An expired session on My badges goes back to Sign in
    Given Ana is signed in to the portal
    And Ana's session expires while My badges is open
    When Ana reloads My badges
    Then getMyRecognition answers status 401
    And the portal clears the stored session and shows Sign in
    And the session key never appears in the page address, in the browser history, or in a log line

  @card:REC-004 @ui @op:Recognition.getLeaderboard @guest @bulk
  Scenario: A leaderboard of 200 people stays usable
    Given Portwood Settings has Leaderboard On true
    And 200 volunteers shown on the leaderboard, Ana among them
    And Ana is signed in to the portal
    When Ana opens the Leaderboard
    Then the list shows the entries a page at a time, ranked by hours
    And Ana can reach every page and her own entry with the keyboard alone

  @card:REC-004 @ui @guest @a11y
  Scenario: My badges works on a phone, zoomed in, and with the keyboard alone
    Given Ana is signed in to the portal
    When Ana opens My badges at 320 pixels wide, and again with the browser zoomed to 200%
    Then nothing is cut off and nothing scrolls sideways
    And every control is reachable with Tab and shows a visible focus ring
    And axe finds no WCAG 2.1 AA violations
