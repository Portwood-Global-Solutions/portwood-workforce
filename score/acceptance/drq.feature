@module:drq
Feature: Data requests
  Privacy and data care: volunteers download their data and ask for deletion from the portal, an
  admin decides, and Portwood anonymizes rather than deletes where hours must be kept. Also the
  nightly retention purge and the clean-up after two Contacts merge.

  # The contract's request kinds and statuses are the Data Request picklist values (Type and Status).

  # ---------------------------------------------------------------------------
  # DRQ-001 Requests: data copies, deletion requests, decisions, anonymizing
  # ---------------------------------------------------------------------------

  @card:DRQ-001 @api @op:DataRequests.requestMyDataAction @guest
  Scenario: The signed-in volunteer asks for a copy of their data or for deletion
    Given a volunteer "Ana Ruiz" with email "ana.ruiz@example.org" and no open Data Request
    And Ana is signed in to the portal
      """
      Data Request = PW_Data_Request__c (PW_Contact__c, PW_Request_Type__c, PW_Status__c, PW_Requester_Email__c, PW_Received_On__c, PW_Due_On__c)
      """
    When Ana asks for deletion of her data (kind "Delete My Data")
    Then a Data Request exists for Ana with Type "Delete My Data", Status "Received", Requester Email "ana.ruiz@example.org", Received On today, and Due On 30 days from today
    And the answer has accepted true and a messageKey
    And a PW_Data_Request_Received email is queued for Ana
    And the call stays within 3 SOQL queries and 2 DML statements

  @card:DRQ-001 @api @op:DataRequests.requestMyDataAction @guest
  Scenario: The signed-in volunteer asks to have their details corrected
    Given a volunteer "Ana Ruiz" with no open Data Request
    And Ana is signed in to the portal
    When Ana asks for a correction (kind "Correct My Data") with details "My last name is Ruiz-Soto"
    Then a Data Request exists for Ana with Type "Correct My Data", Status "Received", and Notes "My last name is Ruiz-Soto"
    And the answer has accepted true

  @card:DRQ-001 @api @op:DataRequests.requestMyDataAction @guest @negative
  Scenario: A correction request without details is refused
    Given a volunteer "Ana Ruiz" is signed in to the portal
    When Ana asks for a correction (kind "Correct My Data") with no details
    Then the call is refused with "PW_Error_Drq_Details_Needed" and status 400
    And no Data Request is created

  @card:DRQ-001 @api @op:DataRequests.requestMyDataAction @guest @negative
  Scenario: Request my data action is refused: You already asked. We'll email you when it's done
    Given a volunteer "Ana Ruiz" with a Data Request of Type "Copy of My Data" and Status "Received"
    And Ana is signed in to the portal
    When Ana asks for a copy of her data again (kind "Copy of My Data")
    Then the call is refused with "PW_Error_Drq_Already_Requested" and status 400
    And Ana still has exactly one open Data Request
    And no email is queued

  @card:DRQ-001 @api @op:DataRequests.requestMyDataAction @guest
  Scenario: A new request is allowed once the earlier one is completed
    Given a volunteer "Ana Ruiz" with a Data Request of Type "Copy of My Data" and Status "Completed"
    And Ana is signed in to the portal
    When Ana asks for a copy of her data (kind "Copy of My Data")
    Then a new Data Request exists for Ana with Type "Copy of My Data" and Status "Received"
    And the answer has accepted true

  @card:DRQ-001 @api @op:DataRequests.downloadMyData @guest
  Scenario: Everything Portwood holds about the signed-in volunteer, as a JSON file
    Given a volunteer "Ana Ruiz" with an Application, 3 Assignments, 2 Time Entries, 1 Registration, 1 Waiver Signature, and 4 Messages
    And a volunteer "Ben Cole" with an Application, 2 Assignments, and 1 Time Entry
    And Ana has an open Data Request of Type "Copy of My Data"
    And Ana is signed in to the portal
    When Ana downloads her data
    Then the answer has a fileName ending in ".json", mimeType "application/json", and the JSON content
    And the content holds Ana's Contact details, her Application, 3 Assignments, 2 Time Entries, 1 Registration, 1 Waiver Signature, and 4 Messages
    And the content holds nothing about Ben
    And the content holds no digest, session, or staff-only field (no Staff Rating, Staff Notes, or Session Key Digest)
    And no file (ContentVersion) is stored
    And Ana's open Copy of My Data request has Status "Completed"
    And the response has the header Cache-Control "no-store"
    And the call stays within 12 SOQL queries, 2 DML statements, and 6000 KB of heap

  @card:DRQ-001 @api @op:DataRequests.downloadMyData @guest @negative @security
  Scenario: Download my data is refused after too many tries
    Given a volunteer "Ana Ruiz" is signed in to the portal
    And Portwood Settings has Public Forms per Hour (One Address) 30, the default
    And the Rate Limit Bucket for Ana's email and address already holds 30 tries this hour
    When Ana downloads her data once more
    Then the call is refused with "PW_Error_Rate_Limited" and status 429
    And the answer holds none of Ana's data

  @card:DRQ-001 @api @op:DataRequests.listDataRequests
  Scenario: Data requests for an admin
    Given Data Requests for "Ana Ruiz" (Type "Delete My Data", Status "Received"), "Ben Cole" (Type "Copy of My Data", Status "Received"), and "Cara Diaz" (Type "Copy of My Data", Status "Completed")
    And an admin with the Admin permission set group
    When the admin lists data requests with status "Received"
    Then the answer lists Ana's and Ben's requests, oldest first, and not Cara's
    And Ana's row has contactName "Ana Ruiz", kind "Delete My Data", status "Received", her requestedOn time, and dueOn
    And the call stays within 1 SOQL query

  @card:DRQ-001 @api @op:DataRequests.listDataRequests @negative @security
  Scenario: List data requests runs in user mode for a user without the Admin permission set
    Given Data Requests for "Ana Ruiz" and "Ben Cole" with Status "Received"
    And a user with no Portwood permission set
    When that user lists data requests with status "Received"
    Then the call is refused with "PW_Error_Not_Authorized" before the service runs
    And the answer holds no Data Request

  @card:DRQ-001 @api @op:DataRequests.listDataRequests @bulk
  Scenario: List 200 data requests in one call
    Given 200 Data Requests with Status "Received", each for a different Contact
    And an admin with the Admin permission set group
    When the admin lists data requests with status "Received"
    Then the answer has 200 rows
    And the call stays within 1 SOQL query and 300 ms of CPU

  @card:DRQ-001 @api @op:DataRequests.decideDataRequests
  Scenario: Approve or decline data requests; approved deletions anonymize the person
    Given a volunteer "Ana Ruiz" with a Data Request of Type "Delete My Data" and Status "Received", 12.5 approved hours, and a live Portal Session
    And a volunteer "Ben Cole" with a Data Request of Type "Delete My Data" and Status "Received"
    And no Waiver Signature for either of them
    And an admin with the Admin permission set group
    When the admin approves Ana's request and, in a second decision, declines Ben's request with note "Still on an open placement"
    Then Ana's Data Request has Status "Completed", Completed On now, and Handled By the admin
    And Ana's Contact has First Name and Last Name replaced with placeholders, no Email or Phone, and Anonymized On today
    And Ana's Portal Session is Revoked
    And Ana's Lifetime Hours are still 12.5
    And Ben's Data Request has Status "Declined" with the note in Notes, and Ben's Contact is unchanged
    And a PW_Data_Request_Declined email is queued for Ben
    And no email is queued for Ana, because her email address is gone
    And each answer has one RecordResult with success true

  @card:DRQ-001 @api @op:DataRequests.decideDataRequests @negative
  Scenario: Declining a data request without a note is refused
    Given a volunteer "Ben Cole" with a Data Request of Type "Delete My Data" and Status "Received"
    And an admin with the Admin permission set group
    When the admin declines Ben's request with no note
    Then the call is refused with "PW_Error_Validation"
    And Ben's Data Request still has Status "Received"

  @card:DRQ-001 @api @op:DataRequests.decideDataRequests
  Scenario: Approving a copy or a correction completes it and tells the person
    Given a volunteer "Ana Ruiz" with a Data Request of Type "Copy of My Data" and Status "Received"
    And a volunteer "Ben Cole" with a Data Request of Type "Correct My Data", Status "Received", and Notes "New phone 555-0101"
    And the admin has already fixed Ben's phone on his Contact
    And an admin with the Admin permission set group
    When the admin approves both requests
    Then both Data Requests have Status "Completed", Completed On today, and Handled By the admin
    And a PW_Data_Ready email is queued for Ana that holds no data, only the way to My data in the portal
    And a PW_Data_Corrected email is queued for Ben
    And the answer has 2 RecordResults with success true

  @card:DRQ-001 @api @op:DataRequests.decideDataRequests @negative
  Scenario: Decide data requests is refused: Signed waivers must be kept for the period your organization set. We kept them and removed the rest
    Given a volunteer "Ana Ruiz" with a Data Request of Type "Delete My Data" and Status "Received"
    And Ana has a Valid Waiver Signature signed 30 days ago
    And Portwood Settings has Keep Signed Waivers (Years) 7, the default
    And an admin with the Admin permission set group
    When the admin approves Ana's request
    Then the answer has one RecordResult for Ana's request with success true and errorKey "PW_Error_Drq_Waiver_Hold"
    And Ana's Contact details are replaced with placeholders
    And Ana's Waiver Signature still exists with its Signed Name, Signed On, and Text Hash
    And Ana's Data Request has Status "Completed" with a note that signed waivers were kept

  @card:DRQ-001 @api @op:DataRequests.decideDataRequests @negative
  Scenario: Decide data requests is refused for more than 200 requests
    Given 201 Data Requests with Status "Received"
    And an admin with the Admin permission set group
    When the admin approves all 201 in one decision
    Then the call is refused with "PW_Error_Too_Many"
    And no Data Request changes

  @card:DRQ-001 @api @op:DataRequests.anonymizeContacts
  Scenario: Replace personal details with placeholders and revoke sessions; hours totals stay for reporting
    Given a volunteer "Ana Ruiz" with email "ana.ruiz@example.org", phone, birthdate, emergency contact, an Application with 5 Application Answers, 3 Messages, 2 live Portal Sessions, and 40 approved hours on Time Entries
    And no Waiver Signature for Ana
    And an admin with the Admin permission set group
    When the admin anonymizes Ana
    Then Ana's Contact has placeholder First and Last Name, no Email, Phone, Birthdate, Mailing City, or Emergency Contact Name and Phone, and Anonymized On today
    And her Application Answers hold no answer text
    And her Messages hold no Subject, Body, or Email Address
    And both Portal Sessions are Revoked
    And her Time Entries still add up to 40 hours and her Lifetime Hours are still 40
    And the answer has contactId Ana, anonymized true, hoursKept 40, sessionsRevoked 2, waiversKept 0, and no errorKey

  @card:DRQ-001 @api @op:DataRequests.anonymizeContacts
  Scenario: Anonymizing keeps signed waivers that are still on hold
    Given a volunteer "Ana Ruiz" with a Valid Waiver Signature signed 30 days ago
    And a volunteer "Ben Cole" with a Waiver Signature that ended 8 years ago
    And Portwood Settings has Keep Signed Waivers (Years) 7, the default
    And an admin with the Admin permission set group
    When the admin anonymizes Ana and Ben
    Then the answer row for Ana has anonymized true, waiversKept 1, and errorKey "PW_Error_Drq_Waiver_Hold"
    And Ben's Waiver Signature has its Signed Name replaced with a placeholder, and his row has waiversKept 0
    And Ana's other personal details are replaced with placeholders
    And the Waiver Signature is unchanged, with its Signed Name, Signed On, and Text Hash

  @card:DRQ-001 @api @op:DataRequests.anonymizeContacts @bulk
  Scenario: Anonymize 200 people in one call
    Given 200 volunteers, each with one Application, one Message, one live Portal Session, and 2 approved hours
    And an admin with the Admin permission set group
    When the admin anonymizes all 200
    Then each of the 200 Contacts has placeholder names and Anonymized On today
    And all 200 Portal Sessions are Revoked
    And every answer row has anonymized true and hoursKept 2
    And the call stays within 6 SOQL queries, 5 DML statements, and 6000 ms of CPU

  @card:DRQ-001 @api @op:DataRequests.anonymizeContacts @negative
  Scenario: Anonymize contacts is refused for more than 200 people
    Given 201 volunteers
    And an admin with the Admin permission set group
    When the admin anonymizes all 201 in one call
    Then the call is refused with "PW_Error_Too_Many"
    And no Contact changes

  @card:DRQ-001 @api @op:DataRequests.requestMyDataAction @op:DataRequests.downloadMyData @guest @negative @security
  Scenario: DataRequests requests refuses a missing, expired, or forged session
    Given a volunteer "Ana Ruiz"
    And these sessions:
      | session                                  |
      | no session                               |
      | a blank session                          |
      | an expired session for Ana               |
      | a revoked session for Ana                |
      | a forged session                         |
      | a Kiosk session without the self scope   |
    When each session calls requestMyDataAction and downloadMyData
    Then every call is refused with "PW_Error_Not_Authorized" and status 401
    And no query runs before the refusal
    And no Data Request, Message, or file is created

  @card:DRQ-001 @api @op:DataRequests.requestMyDataAction @guest @negative @security
  Scenario: A data request cannot be made for someone else
    Given volunteers "Ana Ruiz" and "Ben Cole"
    And Ana is signed in to the portal
    When Ana asks for deletion with a request body that also names Ben's Contact Id
    Then the call is refused with "PW_Error_Validation" and status 400 for the unknown field
    And no Data Request is created for Ben

  # ---------------------------------------------------------------------------
  # DRQ-002 Care: nightly retention purge and merge follow-up
  # ---------------------------------------------------------------------------

  @card:DRQ-002 @api @op:DataRequests.runRetentionPurge @system
  Scenario: Nightly, purge what the org's retention settings say to (declined applications, old logs, old registrations)
    Given Portwood Settings has Keep Messages (Days) 730, Keep Declined Applications (Days) 365, Keep Past Event Sign-Ups (Days) 730, and Keep Error Logs (Days) 30, the defaults
    And 3 Applications with Status "Declined" reviewed 400 days ago and 2 reviewed 100 days ago
    And 4 Messages sent 800 days ago and 5 sent 30 days ago
    And 2 Registrations on an Event that ended 4 years ago and 3 on an Event that ended last month
    And 6 Portwood Error Logs from 45 days ago and 2 from yesterday
    When the nightly PW_RetentionPurgeJob runs as of today
    Then the 3 old declined Applications, the 4 old Messages, the 2 old Registrations, and the 6 old Error Logs are gone
    And the 2 recent Applications, 5 recent Messages, 3 recent Registrations, and 2 recent Error Logs remain
    And the answer has applicationsPurged 3, messagesPurged 4, registrationsPurged 2, and errorLogsPurged 6
    And no Application with any other Status is purged, however old

  @card:DRQ-002 @api @op:DataRequests.runRetentionPurge @system @bulk
  Scenario: The retention purge handles 200 old records in one batch
    Given Portwood Settings has Keep Messages (Days) 730
    And 200 Messages sent 800 days ago
    When PW_RetentionPurgeJob runs one batch of 200 as of today
    Then all 200 Messages are gone
    And the batch stays within 5 SOQL queries, 4 DML statements, and 8000 ms of CPU

  @card:DRQ-002 @api @op:DataRequests.followUpMerges @system
  Scenario: After Contact merges, re-parent Portwood records and rebuild hours
    Given a Contact "Ana Ruiz" with 10 approved hours on Time Entries and 2 Assignments
    And a duplicate Contact "Ana R." with 5 approved hours, 1 Assignment, 1 Registration, and 1 Application
    And the two were merged with "Ana Ruiz" as the survivor
      """
      Time Entry = PW_Time_Entry__c (PW_Contact__c)
      Assignment = PW_Assignment__c (PW_Contact__c)
      Registration = PW_Registration__c (PW_Registrant__c)
      Application = PW_Application__c (PW_Contact__c)
      Contact rollups = PW_Lifetime_Hours__c, PW_Shifts_Completed__c
      """
    When the system follows up the merge with survivor "Ana Ruiz" and merged Id of "Ana R."
    Then every Time Entry, Assignment, Registration, and Application points at "Ana Ruiz"
    And Ana's Lifetime Hours are 15 and her Shifts Completed counts all 3 Assignments that were completed
    And the answer is 1

  @card:DRQ-002 @api @op:DataRequests.followUpMerges @system @bulk
  Scenario: Follow up 200 merges in one call
    Given 200 merged pairs of Contacts, each loser holding 1 Time Entry of 2 hours and 1 Assignment
    When the system follows up all 200 merges
    Then each survivor has the loser's Time Entry and Assignment and 2 more Lifetime Hours
    And the answer is 200
    And the call stays within 6 SOQL queries, 5 DML statements, and 6000 ms of CPU

  @card:DRQ-002 @api @op:DataRequests.followUpMerges @system @negative
  Scenario: Follow up merges is refused for more than 200 merges
    Given 201 merged pairs of Contacts
    When the system follows up all 201 in one call
    Then the call is refused with "PW_Error_Too_Many"
    And no record is re-parented

  # ---------------------------------------------------------------------------
  # DRQ-003 Handle a data request (Console)
  # ---------------------------------------------------------------------------

  @card:DRQ-003 @api @ui @op:DataRequests.listDataRequests @op:DataRequests.decideDataRequests
  Scenario: An admin approves a deletion and the person is anonymized
    Given a volunteer "Ana Ruiz" with a Data Request of Type "Delete My Data" and Status "Received" and no Waiver Signature
    And an admin on the Privacy screen
    When the admin opens Ana's request and clicks Approve
    Then the queue shows the request as Completed
    And Ana's name on her Contact is a placeholder and Anonymized On is today
    And Ana's portal sessions are revoked

  @card:DRQ-003 @api @ui @op:DataRequests.anonymizeContacts
  Scenario: Hours totals stay after anonymizing
    Given a volunteer "Ana Ruiz" with 40 approved hours in Program "Community Meals"
    And the Program's approved-hours total is 300
    And an admin on the Privacy screen
    When the admin anonymizes Ana
    Then the screen shows 40 hours kept
    And the Program's approved-hours total is still 300
    And Ana's Lifetime Hours are still 40

  @card:DRQ-003 @api @ui @op:DataRequests.decideDataRequests
  Scenario: A copy request makes a file the person can download
    Given a volunteer "Ana Ruiz" with a Data Request of Type "Copy of My Data" and Status "Received"
    And an admin on the Privacy screen
    When the admin opens Ana's request and clicks Approve
    Then the queue shows the request as Completed
    And a PW_Data_Ready email is queued for Ana with the way to My data in the portal
    And when Ana signs in and downloads her data she gets a JSON file of her records

  @card:DRQ-003 @ui @op:DataRequests.decideDataRequests @negative
  Scenario: The Privacy screen explains a waiver hold
    Given a Data Request of Type "Delete My Data" for a person with a Waiver Signature still on hold
    And an admin on the Privacy screen
    When the admin approves the request and its RecordResult has errorKey "PW_Error_Drq_Waiver_Hold"
    Then the screen shows that message in plain words
    And the request shows as Completed

  @card:DRQ-003 @ui @op:DataRequests.decideDataRequests @negative
  Scenario: The Privacy screen explains picking too many at once
    Given 201 Data Requests in the queue
    And an admin on the Privacy screen
    When the admin selects all 201 and clicks Approve
    Then the screen shows the message for "PW_Error_Too_Many" in plain words

  @card:DRQ-003 @ui @op:DataRequests.listDataRequests @a11y
  Scenario: The Privacy queue works by keyboard with 200 requests
    Given 200 Data Requests in the fixtures
    And an admin on the Privacy screen
    When the admin pages, sorts, and opens a request using only the keyboard
    Then every control is reachable with visible focus
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------
  # DRQ-004 Get or delete your data (portal)
  # ---------------------------------------------------------------------------

  @card:DRQ-004 @api @ui @op:DataRequests.requestMyDataAction @op:DataRequests.downloadMyData @guest
  Scenario: A volunteer asks for a copy and downloads it
    Given a volunteer "Ana Ruiz" with 2 Assignments and 1 Time Entry
    And Ana is signed in to the portal
    When Ana clicks her name, then My data, then Get a copy, and downloads the copy
    Then a Data Request of Type "Copy of My Data" exists for Ana
    And the page says her request was received
    And the downloaded JSON file holds her 2 Assignments and 1 Time Entry

  @card:DRQ-004 @api @ui @op:DataRequests.requestMyDataAction @guest
  Scenario: A deletion request goes to the admin
    Given a volunteer "Ana Ruiz" is signed in to the portal
    And an admin with the Admin permission set group
    When Ana clicks Delete my data on the My data page and confirms
    Then a Data Request of Type "Delete My Data" and Status "Received" exists for Ana
    And the page says an admin will look at it and she will get an email
    And the admin sees Ana's request in listDataRequests with status "Received"
    And Ana's Contact is not changed yet

  @card:DRQ-004 @api @ui @op:DataRequests.downloadMyData @guest @security
  Scenario: A copy is built only for the signed-in person and never stored
    Given volunteers "Ana Ruiz" and "Ben Cole"
    And Ana downloaded her data
    And Ben is signed in to the portal
    When Ben downloads his data, with a request body that also names Ana's Contact Id
    Then the call is refused with "PW_Error_Validation" for the unknown field
    And when Ben downloads with an empty body, the content holds only Ben's records
    And no ContentVersion, URL, or link to either copy exists to share

  @card:DRQ-004 @ui @op:DataRequests.requestMyDataAction @guest @negative
  Scenario: The My data page explains a request that is already open
    Given a volunteer "Ana Ruiz" with an open Data Request of Type "Copy of My Data"
    And Ana is signed in to the portal
    When Ana clicks Get a copy and the answer is "PW_Error_Drq_Already_Requested"
    Then the page shows that message in plain words

  @card:DRQ-004 @ui @op:DataRequests.downloadMyData @guest @negative
  Scenario: The My data page explains too many download tries
    Given a volunteer "Ana Ruiz" is signed in to the portal
    When Ana downloads her copy and the answer is "PW_Error_Rate_Limited"
    Then the page shows that message in plain words

  @card:DRQ-004 @ui @op:DataRequests.requestMyDataAction @guest @security
  Scenario: The My data page sends a person without a live session to Sign in
    Given the browser holds no session
    When a person opens the My data page
    Then the page shows Sign in and calls no signed-in operation
    And when a stored session answers 401 on Get a copy, the stored session is cleared and Sign in is shown
    And the session goes only in the POST body, never in a URL or a log line

  @card:DRQ-004 @ui @op:DataRequests.requestMyDataAction @guest @a11y
  Scenario: The My data page works by keyboard, on a small screen, and zoomed in
    Given a volunteer "Ana Ruiz" is signed in to the portal
    When Ana uses the My data page with only the keyboard at 320 px wide and at 200% zoom
    Then every control is reachable with visible focus and nothing is cut off
    And axe finds no WCAG 2.1 AA violations

  @card:DRQ-006 @api @security
  Scenario: Anonymizing a person leaves no name, email, or signature behind
    Given "Ava Reed" in the household Account "Reed Household", with a second data request she sent, and a signed waiver with ink and a PDF
    And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
    When "Adrian Admin" anonymizes "Ava Reed"
    Then the household Account is named with the Anonymized label, her other data request has no requester email, and the waiver keeps no ink image or PDF Id
    And every word shown for her comes from a label

  @card:DRQ-006 @api @bulk
  Scenario: A person's data export includes all their messages
    Given "Ava Reed" has 1200 Messages
    When "Ava Reed" downloads her data from the portal
    Then the export holds all 1200 Messages
