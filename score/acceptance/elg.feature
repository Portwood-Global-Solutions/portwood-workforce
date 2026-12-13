@module:elg
Feature: Eligibility
  The one place that decides whether a person may take a shift or serve in a role. The portal, the
  Console, Flow, and the API all get the same answer, with the exact reason and the next step when
  the answer is no. The checks run in the order of the active Eligibility Check records.

  # ---------------------------------------------------------------------------
  # ELG-001 Eligibility service: checks
  # ---------------------------------------------------------------------------

  @card:ELG-001 @api @op:Eligibility.checkEligibility
  Scenario: Check whether each person may take each shift, and list every reason when not
    Given a Role "Warehouse Sorter" with Minimum Age 16 and Role Requirements for the Waiver Template "General Waiver 2027" and the Course "Forklift Safety"
      """
      Role = PW_Role__c (PW_Minimum_Age__c = 16)
      Role Requirement = PW_Role_Requirement__c (PW_Role__c, PW_Requirement__c)
      Requirement = PW_Requirement__c (PW_Requirement_Type__c = Waiver | Training, PW_Blocking__c = true)
      Waiver Signature = PW_Waiver_Acceptance__c (PW_Contact__c, PW_Waiver_Template__c, PW_Status__c, PW_Expires_On__c)
      Credential = PW_Qualification__c (PW_Contact__c, PW_Qualification_Type__c = Training, PW_Status__c, PW_Expires_On__c)
      """
    And a Shift "Saturday Food Sort" tomorrow from 9:00 to 12:00 for that Role, with 1 Open Spot
    And an Active volunteer "Ana Ruiz", age 30, with a Valid waiver and a Valid "Forklift Safety" Credential
    And an Active volunteer "Ben Cole", age 15, with no Waiver Signature and an Expired "Forklift Safety" Credential
    And an Active volunteer "Cal Diaz", age 40, with a Valid waiver and Credential and a Confirmed Assignment tomorrow from 10:00 to 13:00
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator checks Ana, Ben, and Cal against the shift
    Then the answer has 3 results, one per person and shift
    And Ana's result has eligible true and no reasons
    And Ben's result has eligible false and blocking reasons with codes "BelowMinimumAge", "MissingWaiver", and "ExpiredCredential", in that order
    And each of Ben's reasons has a messageKey, and the waiver and credential reasons have a requirementId and an actionKey
    And Cal's result has eligible false and a blocking reason with code "Overlap"
    And nothing is written
    And the call stays within 10 SOQL queries and 0 DML statements

  @card:ELG-001 @api @op:Eligibility.checkEligibility
  Scenario: A Do Not Place person and a full shift are both reasons
    Given a full Shift "Saturday Food Sort" tomorrow with 1 People Needed and 1 Confirmed Assignment
    And a volunteer "Dee Shah" with Volunteer Status "Do Not Place"
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator checks Dee against the shift
    Then Dee's result has eligible false with reasons "DoNotPlace" (blocking) and "CapacityFull"

  @card:ELG-001 @api @op:Eligibility.checkEligibility
  Scenario: A minor whose waiver needs a guardian is told so
    Given the Waiver Template "General Waiver 2027" has Guardian Signs for Minors checked
    And Portwood Settings has Age Needing a Guardian 18
    And a volunteer "Mia Ruiz", age 15, with a Waiver Signature Signed By "Self" and no Guardian
    And a Shift tomorrow whose Role needs that waiver and has no Minimum Age
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator checks Mia against the shift
    Then Mia's result has eligible false and a blocking reason with code "GuardianRequired"

  @card:ELG-001 @api @op:Eligibility.checkEligibility
  Scenario: An inactive Eligibility Check is skipped
    Given the Eligibility Check "Skills" has Active unchecked
    And a Role "Translator" with a Role Requirement for the Skill "Spanish"
    And a Shift tomorrow for that Role with Open Spots
    And an Active volunteer "Ana Ruiz" with no Volunteer Skill records and nothing else missing
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator checks Ana against the shift
    Then Ana's result has eligible true and no "MissingSkill" reason

  @card:ELG-001 @api @op:Eligibility.checkRoleClearance
  Scenario: Check whether each person is cleared for each role (screening, training, checks), ignoring dates and capacity
    Given a Role "Youth Mentor" with Role Requirements for a Background Check and the Course "Child Safety"
    And a Role "Greeter" with no Role Requirements
    And every shift of "Youth Mentor" is full
    And a volunteer "Ana Ruiz" with a Valid Background Check Credential and a Valid "Child Safety" Credential
    And a volunteer "Ben Cole" with a Background Check whose Status is not clear, and no "Child Safety" Credential
    And Ana has a Confirmed Assignment that overlaps a "Youth Mentor" shift
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator checks Ana and Ben against both roles
    Then the answer has 4 results, each with a roleId and no shiftId
    And Ana is eligible for both roles, with no "CapacityFull" or "Overlap" reason
    And Ben is eligible for "Greeter"
    And Ben's "Youth Mentor" result has eligible false with reasons "BackgroundCheckNotClear" and "MissingTraining"
    And the call stays within 8 SOQL queries and 0 DML statements

  @card:ELG-001 @api @op:Eligibility.checkMyEligibility @guest
  Scenario: Tell the signed-in person which of these shifts they can take, and what to do about the rest
    Given an Active volunteer "Ana Ruiz" with a Valid waiver, signed in to the portal
    And an open Shift "Saturday Food Sort" tomorrow that needs only the waiver
    And an open Shift "Forklift Crew" tomorrow afternoon whose Role needs the Course "Forklift Safety"
    When Ana asks which of the two shifts she can take
    Then the answer has 2 results, each with Ana's contactId
    And "Saturday Food Sort" has eligible true
    And "Forklift Crew" has eligible false with reason "MissingTraining", an actionKey, and an actionUrl to start the course
    And the call stays within 10 SOQL queries and 0 DML statements

  @card:ELG-001 @api @op:Eligibility.checkMyEligibility @guest @security
  Scenario: The signed-in person can only ask about themselves
    Given volunteers "Ana Ruiz" and "Ben Cole"
    And Ana is signed in to the portal
    And an open Shift "Saturday Food Sort" tomorrow
    When Ana asks about the shift with a body that also carries Ben's contactId
    Then the call answers status 400 for the unknown field, or the answer has only Ana's result
    And no result in the answer is about Ben

  @card:ELG-001 @api @op:Eligibility.checkMyEligibility @guest @negative @security
  Scenario: A shift the person may not see is refused
    Given an Invite Only Shift "Board Retreat Setup" tomorrow
    And an Active volunteer "Ana Ruiz" with no Invite for it, signed in to the portal
    When Ana asks whether she can take "Board Retreat Setup"
    Then the shift is answered as "PW_Error_Elg_Unknown_Shift" and Ana stays signed in
    And the answer reveals nothing about the shift

  @card:ELG-001 @api @op:Eligibility.checkEligibility @negative
  Scenario: Check eligibility is refused: We couldn't find that shift. It may have been cancelled
    Given a volunteer "Ana Ruiz"
    And a Shift "Saturday Food Sort" that was deleted
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator checks Ana against the deleted shift's Id
    Then the call is refused with "PW_Error_Elg_Unknown_Shift"

  @card:ELG-001 @api @op:Eligibility.checkEligibility @negative
  Scenario: Check eligibility is refused: One of your organization's own sign-up checks stopped working. Tell your admin
    Given an active Eligibility Check "Local Rule" with Order 70 whose Check Class throws an error
      """
      Eligibility Check = PW_Eligibility_Check__mdt (PW_Check_Class__c = a test class that throws, PW_Order__c = 70, PW_Active__c = true, PW_Blocking__c = true)
      """
    And a volunteer "Ana Ruiz" and an open Shift tomorrow
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator checks Ana against the shift
    Then the call is refused with "PW_Error_Elg_Rule_Failed"
    And a PW_Error_Log_Event__e event is published naming the Check Class

  @card:ELG-001 @api @op:Eligibility.checkEligibility @negative
  Scenario: Check eligibility is refused with no people or no shifts
    Given a coordinator with the PW_Coordinator permission set group
    When the coordinator checks an empty list of people against one shift
    Then the call is refused with "PW_Error_Validation"

  @card:ELG-001 @api @op:Eligibility.checkEligibility @negative
  Scenario: Check eligibility is refused for more than 50 shifts or 200 people
    Given 51 open shifts and 201 volunteers
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator checks 1 person against 51 shifts, and then 201 people against 1 shift
    Then both calls are refused with "PW_Error_Too_Many"

  @card:ELG-001 @api @op:Eligibility.checkEligibility @negative @security
  Scenario: Eligibility checks see nothing for a user without a Portwood permission set
    Given a volunteer "Ana Ruiz" and an open Shift tomorrow
    And a user with none of the PW_Coordinator, PW_Shift_Lead, PW_Event_Staff, or PW_Chapter_Coordinator permission set groups
    When that user checks Ana against the shift
    Then the call is refused with "PW_Error_Not_Authorized" before the service runs
    And the answer holds no reason about Ana's waivers or credentials

  @card:ELG-001 @api @op:Eligibility.checkMyEligibility @guest @negative @security
  Scenario: Eligibility checks refuses a missing, expired, or forged session
    Given an open Shift "Saturday Food Sort" tomorrow
    And these sessions:
      | session                                 |
      | no session                              |
      | a blank session                         |
      | an expired session                      |
      | a revoked session                       |
      | a forged session                        |
      | a Lead session without the self scope   |
    When checkMyEligibility is called for the shift with each session in the table
    Then every call answers status 401 with "PW_Error_Not_Authorized"
    And no query runs before the session check

  @card:ELG-001 @api @op:Eligibility.checkEligibility @bulk
  Scenario: Check 200 people against 50 shifts in one call
    Given 50 open shifts on 5 Roles, each Role with 2 Role Requirements, made by the factory
    And 200 Active volunteers with mixed waivers and Credentials, made by the factory
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator checks the 200 people against the 50 shifts
    Then the answer has 10000 results
    And the call stays within 10 SOQL queries, 0 DML statements, 2000 ms of CPU, and 20000 rows

  @card:ELG-001 @api @op:Eligibility.checkRoleClearance @bulk
  Scenario: Check 200 people against 50 roles in one call
    Given 50 Roles, each with 2 Role Requirements, made by the factory
    And 200 volunteers with mixed Credentials, made by the factory
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator checks the 200 people against the 50 roles
    Then the answer has one result per person and role
    And the call stays within 8 SOQL queries, 0 DML statements, and 1500 ms of CPU

  @card:ELG-001 @api @op:Eligibility.checkMyEligibility @guest @bulk
  Scenario: The signed-in person checks 50 shifts in one call
    Given an Active volunteer "Ana Ruiz" signed in to the portal
    And 50 open shifts on 5 Roles, made by the factory
    When Ana asks about all 50 shifts
    Then the answer has 50 results, all with Ana's contactId
    And the call stays within 10 SOQL queries, 0 DML statements, and 1500 ms of CPU

  # ---------------------------------------------------------------------------
  # ELG-002 Eligibility service: compliance
  # ---------------------------------------------------------------------------

  @card:ELG-002 @api @op:Eligibility.getComplianceSummary
  Scenario: Give the compliance badge and requirement list for each person (Volunteer 360, the volunteer summary card)
    Given active blocking Requirements "General Waiver 2027" (Waiver) and "Food Handler" (Certification)
    And a volunteer "Ana Ruiz" with a Valid waiver expiring in 200 days and a Valid "Food Handler" Credential expiring in 300 days
    And a volunteer "Ben Cole" with a Valid waiver and a Valid "Food Handler" Credential expiring in 20 days
    And a volunteer "Cal Diaz" with an Expired waiver and no "Food Handler" Credential
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator asks for the compliance summary of Ana, Ben, and Cal
    Then Ana's badge is "Green", both items are "Met", and nextExpiry is the waiver's Expires On
    And Ben's badge is "Amber" and his "Food Handler" item is "Expiring" with expiresOn in 20 days
    And Cal's badge is "Red", his waiver item is "Expired" and his "Food Handler" item is "Missing", both blocking
    And each item has its requirementId, requirementType, and name
    And the call stays within 6 SOQL queries and 0 DML statements

  @card:ELG-002 @api @op:Eligibility.getMyComplianceSummary @guest
  Scenario: Give the signed-in person their own to-dos, such as "Sign the 2027 waiver"
    Given an active blocking Requirement for the Waiver Template "General Waiver 2027"
    And a volunteer "Ana Ruiz" whose waiver for the 2026 version Expired yesterday, signed in to the portal
    And a volunteer "Ben Cole" with a Missing background check
    When Ana asks for her own compliance summary
    Then the answer has Ana's contactId and badge "Red"
    And one item for "General Waiver 2027" with state "Expired" and an actionKey to sign it
    And nothing in the answer is about Ben
    And the call stays within 6 SOQL queries and 0 DML statements

  @card:ELG-002 @api @op:Eligibility.getComplianceSummary @negative
  Scenario: Compliance summary is refused with no people or more than 200
    Given 201 volunteers
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator asks for the summary of an empty list, and then of all 201
    Then the first call is refused with "PW_Error_Validation"
    And the second call is refused with "PW_Error_Too_Many"

  @card:ELG-002 @api @op:Eligibility.getComplianceSummary @negative @security
  Scenario: Compliance summary shows nothing to a user without a Portwood permission set
    Given a volunteer "Ana Ruiz" with a Valid waiver
    And a user with none of the PW_Coordinator, PW_Shift_Lead, PW_Event_Staff, or PW_Chapter_Coordinator permission set groups
    When that user asks for Ana's compliance summary
    Then the call is refused with "PW_Error_Not_Authorized" before the service runs
    And the answer holds no items about Ana's waivers, credentials, or background checks

  @card:ELG-002 @api @op:Eligibility.getMyComplianceSummary @guest @negative @security
  Scenario: Eligibility compliance refuses a missing, expired, or forged session
    Given these sessions:
      | session                                 |
      | no session                              |
      | a blank session                         |
      | an expired session                      |
      | a revoked session                       |
      | a forged session                        |
      | a Kiosk session without the self scope  |
    When getMyComplianceSummary is called with each session in the table
    Then every call answers status 401 with "PW_Error_Not_Authorized"
    And no query runs before the session check

  @card:ELG-002 @api @op:Eligibility.getComplianceSummary @bulk
  Scenario: Compliance summaries for 200 people in one call
    Given 4 active Requirements and 200 volunteers with mixed waivers and Credentials, made by the factory
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator asks for the summary of all 200
    Then the answer has 200 summaries, each with a badge and 4 items
    And the call stays within 6 SOQL queries, 0 DML statements, and 1500 ms of CPU

  # ---------------------------------------------------------------------------
  # ELG-003 Check if someone is cleared to serve (LWC)
  # ---------------------------------------------------------------------------

  @card:ELG-003 @api @ui @op:Eligibility.getComplianceSummary
  Scenario: A cleared person shows green
    Given a volunteer "Ana Ruiz" who meets every active Requirement
    When a coordinator opens Ana's Contact record page
    Then the compliance card shows a Green badge with the word "Cleared" and an icon, not color alone
    And it lists each requirement as met

  @card:ELG-003 @api @ui @op:Eligibility.getComplianceSummary
  Scenario: A person missing training shows what is missing
    Given an active blocking Requirement of Type "Training" for the Course "Forklift Safety"
    And a volunteer "Ben Cole" with no "Forklift Safety" Credential and everything else met
    When a coordinator opens Ben's Contact record page
    Then the compliance card shows a Red badge in words and with an icon
    And it lists "Forklift Safety" as missing, with what to do next

  @card:ELG-003 @api @ui @op:Eligibility.checkRoleClearance
  Scenario: A role check says yes or why not
    Given a Role "Youth Mentor" that needs a Background Check, and a Role "Greeter" with no Role Requirements
    And a volunteer "Ben Cole" with no Background Check
    And a coordinator has Ben's Contact record page open
    When the coordinator picks "Greeter" in Check a role, then picks "Youth Mentor"
    Then the card says yes for "Greeter"
    And for "Youth Mentor" it says no, with the reason for "BackgroundCheckNotClear" in plain words

  @card:ELG-003 @ui @op:Eligibility.getComplianceSummary @negative
  Scenario: The compliance card shows plain messages when a call fails
    Given a coordinator has a Contact record page open with the compliance card
    When the Apex calls fail in turn with "PW_Error_Validation" and "PW_Error_Too_Many"
    Then the card shows the message for each label key in plain words

  @card:ELG-003 @ui @op:Eligibility.getComplianceSummary @bulk
  Scenario: A compliance card with 200 requirement lines renders and pages
    Given a volunteer with 200 requirement lines in their summary
    When a coordinator opens the volunteer's Contact record page
    Then the compliance card renders the first page and can page through all 200

  @card:ELG-003 @ui @a11y
  Scenario: The compliance card works by keyboard alone
    Given a coordinator has a Contact record page open with the compliance card
    When the coordinator runs a role check using only the keyboard
    Then every control is reachable with visible focus
    And the Jest accessibility check finds no violations
    And the Open in Console link opens the person in the Console

  # ---------------------------------------------------------------------------------------------
  # ELG-005 Screening clearance on portal paths (A23)
  # ---------------------------------------------------------------------------------------------

  @card:ELG-005 @api @op:Eligibility.checkMyEligibility @guest
  Scenario: A cleared volunteer can take a screened shift from the portal
    Given the role "Mentor" needs the plan "Mentor Screening", and "Ana Ruiz" passed every required step
    And a Saturday "Mentor" shift
    When Ana, signed in to the portal, asks whether she can take it
    Then the answer says she is eligible, read through Screening.getClearanceAsSystem
    And "Ben Cole", with a Not Started required step, is told to finish screening

  @card:ELG-005 @api @op:Eligibility.checkMyEligibility @bulk
  Scenario: Check 200 people for a screened role from the portal path in one call
    Given 200 volunteers on "Mentor Screening", half of them cleared
    When the group check runs for them and a Saturday "Mentor" shift
    Then the 100 cleared volunteers are eligible and the rest are not, within the budget
