@module:grp
Feature: Groups
  Families, company teams, and school groups that sign up together, and the household managers who
  book for minors. Companies ask for team days and get a partner report with matching amounts.
  Court, school, and scholarship hours are tracked to a target and end with a verification letter.

  # ---------------------------------------------------------------------------------------------
  # GRP-001 Groups service: groups
  # ---------------------------------------------------------------------------------------------

  @card:GRP-001 @api @op:Groups.saveGroup
  Scenario: Save a group or household
    Given a coordinator
    And an adult volunteer "Maria Rivera" with no group
    When the coordinator saves a group named "Rivera Family" of kind "Family" with Maria as the leader
      """
      draft = { name: "Rivera Family", kind: "Family", leaderContactId: <Maria> }
      Volunteer Group = PW_Volunteer_Group__c (Name, PW_Group_Type__c, PW_Leader__c, PW_Active__c)
      Group Member = PW_Group_Member__c (PW_Volunteer_Group__c, PW_Contact__c, PW_Member_Type__c)
      """
    Then a Volunteer Group "Rivera Family" exists with Group Type "Family", Leader Maria, and Active checked
    And Maria has a Group Member record in it with Member Type "Leader" and Joined On today
    And the answer has name "Rivera Family", kind "Family", leaderName "Maria Rivera", and memberCount 1
    And the call stays within 3 SOQL queries and 2 DML statements

  @card:GRP-001 @api @op:Groups.saveGroup @negative
  Scenario: Save group is refused when the group has no name
    Given a coordinator
    And an adult volunteer "Maria Rivera"
    When the coordinator saves a group with a blank name, kind "Family", and Maria as the leader
    Then the call is refused with "PW_Error_Validation"
    And no Volunteer Group is created

  @card:GRP-001 @api @op:Groups.saveGroup @negative @security
  Scenario: A user with no Portwood permission set cannot save or see groups
    Given a user with none of the Admin, Coordinator, or ChapterCoordinator permission set groups
    And a Volunteer Group "Chen Family" made by the factory
    When that user saves a group named "Oak Street Neighbors" of kind "Community Group"
    Then the call is refused with "PW_Error_Not_Authorized" before the service runs
    And no Volunteer Group "Oak Street Neighbors" is created
    And a query for Volunteer Groups run as that user returns no rows

  @card:GRP-001 @api @op:Groups.addMembers
  Scenario: Staff add people to a group (the Add to Group quick action)
    Given a coordinator
    And a Volunteer Group "Acme Logistics Team" of Group Type "Company Team" led by "Pat Morgan"
    And an existing volunteer "Ana Ruiz" who is not in the group
    When the coordinator adds two members: Ana by her Contact, and a new person "Ben Cole" with email "ben.cole@example.org", both with role "Member"
      """
      groupId = <Acme Logistics Team>
      members = [
        { contactId: <Ana>, firstName: "Ana", lastName: "Ruiz", role: "Member" },
        { firstName: "Ben", lastName: "Cole", email: "ben.cole@example.org", role: "Member" }
      ]
      """
    Then a new Contact "Ben Cole" exists with Email "ben.cole@example.org"
    And Ana and Ben each have a Group Member record in the group with Member Type "Member"
    And no second Contact named "Ana Ruiz" is created
    And the answer lists 2 members, each with minor false
    And with Make Households on, the call stays within 8 SOQL queries and 4 DML statements, Ben's household Account and his move into it among them (A36)

  @card:GRP-001 @api @op:Groups.addMembers @negative
  Scenario: Add members is refused: A minor needs a parent or guardian in the group
    Given a coordinator
    And a Volunteer Group "Northside High Key Club" of Group Type "School" led by teacher "Rosa Diaz"
    And Portwood Settings has Age Needing a Guardian 18
    And a volunteer "Leo Rivera" born 15 years ago whose Guardian is "Maria Rivera", and Maria is not in the group
    When the coordinator adds Leo to the group with role "Minor"
    Then the call is refused with "PW_Error_Grp_Minor_Needs_Guardian"
    And Leo has no Group Member record in the group

  @card:GRP-001 @api @op:Groups.addMembers @bulk
  Scenario: Staff add 100 people to a company team in one call
    Given a coordinator
    And a Volunteer Group "Harbor Credit Union Crew" of Group Type "Company Team"
    And 100 adult volunteers made by the factory, none in the group
    When the coordinator adds all 100 to the group with role "Member" in one call
    Then the group has 101 Group Member records, counting its leader
    And the answer lists 100 members
    And the call stays within 4 SOQL queries, 2 DML statements, and 1500 ms of CPU

  @card:GRP-001 @api @op:Groups.getMyGroup @guest
  Scenario: The group or household the signed-in volunteer leads, with members
    Given a Volunteer Group "Rivera Family" of Group Type "Family" led by "Maria Rivera"
    And its members are Maria (Leader), "Carlos Rivera" (Member), and "Leo Rivera" (Minor, born 15 years ago, Guardian Maria)
    And Leo has no current Waiver Signature and Carlos has one that is current
    And another group, "Chen Family", that Maria is not in
    And Maria is signed in to the portal
    When Maria opens her group
    Then the answer's details have name "Rivera Family", kind "Family", leaderName "Maria Rivera", and memberCount 3
    And the answer lists 3 members: Leo with role "Minor", minor true, and waiverCurrent false; Carlos with waiverCurrent true
    And no member of "Chen Family" is in the answer
    And the answer holds only the fields of MyGroup, GroupView, and GroupMemberView

  @card:GRP-001 @api @op:Groups.getMyGroup @guest @negative
  Scenario: Get my group is refused: Only the group's leader can do that
    Given a Volunteer Group "Rivera Family" led by "Maria Rivera"
    And "Carlos Rivera" is in it with Member Type "Member"
    And Carlos is signed in to the portal
    When Carlos opens his group
    Then the call is refused with "PW_Error_Grp_Not_Leader" and status 400
    And no member list is returned

  @card:GRP-001 @api @op:Groups.addMyGroupMembers @guest
  Scenario: A group leader or household manager adds members
    Given a Volunteer Group "Rivera Family" of Group Type "Family" led by "Maria Rivera", who Manages Household
    And Portwood Settings has Age Needing a Guardian 18
    And Maria is signed in to the portal
    When Maria adds "Leo Rivera", born 15 years ago, with role "Minor"
      """
      members = [ { firstName: "Leo", lastName: "Rivera", birthdate: <today minus 15 years>, role: "Minor" } ]
      Contact.PW_Guardian__c, Contact.PW_Is_Minor__c
      """
    Then a new Contact "Leo Rivera" exists with Guardian Maria and Is Minor checked
    And Leo has a Group Member record in "Rivera Family" with Member Type "Minor"
    And the answer lists Leo with role "Minor", minor true, and waiverCurrent false
    And the call stays within 12 SOQL queries and 7 DML statements

  @card:GRP-001 @api @op:Groups.addMyGroupMembers @guest @negative
  Scenario: Add my group members is refused for a child under 13 added as a member
    Given a Volunteer Group "Rivera Family" led by "Maria Rivera"
    And Maria is signed in to the portal
    When Maria adds "Sofia Rivera", born 10 years ago, with email "sofia@example.org" and role "Member"
    Then the call is refused with "PW_Error_Grp_Too_Young" and status 400
    And no Contact "Sofia Rivera" is created
    And no Group Member is created

  @card:GRP-001 @api @op:Groups.addMyGroupMembers @guest @negative @security
  Scenario: A group leader cannot add a person from outside their group by Id
    Given a Volunteer Group "Rivera Family" led by "Maria Rivera"
    And a volunteer "Ana Ruiz" who is in no group Maria leads
    And Maria is signed in to the portal
    When Maria adds Ana by her Contact Id with role "Member"
    Then the call is refused with "PW_Error_Not_Found" and status 404, and the person stays signed in
    And Ana has no Group Member record in "Rivera Family"
    And Ana's Contact is unchanged

  @card:GRP-001 @api @op:Groups.addMyGroupMembers @guest @bulk
  Scenario: A group leader adds 20 members in one call
    Given a Volunteer Group "Grace Church Youth" of Group Type "Faith Group" led by "Tom Baker"
    And Tom is signed in to the portal
    When Tom adds 20 new adult members with role "Member" in one call
    Then the group has 21 Group Member records, counting Tom
    And 20 new Contacts exist
    And the call stays within 12 SOQL queries, 7 DML statements, and 1000 ms of CPU

  @card:GRP-001 @api @op:Groups.removeMyGroupMember @guest
  Scenario: A group leader takes someone out of their group (their Contact stays)
    Given a Volunteer Group "Rivera Family" led by "Maria Rivera" with member "Carlos Rivera"
    And Maria is signed in to the portal
    When Maria removes Carlos's Group Member record
    Then Carlos has no Group Member record in "Rivera Family"
    And Carlos's Contact still exists, unchanged
    And the answer is Maria's group with memberCount 1 and no member named Carlos
    And the call stays within 4 SOQL queries and 1 DML statement

  @card:GRP-001 @api @op:Groups.removeMyGroupMember @guest @negative @security
  Scenario: A group leader cannot remove a member of someone else's group
    Given a Volunteer Group "Rivera Family" led by "Maria Rivera"
    And a Volunteer Group "Chen Family" led by "Wei Chen" with member "Lin Chen"
    And Maria is signed in to the portal
    When Maria removes Lin's Group Member record from "Chen Family"
    Then the call is refused with "PW_Error_Not_Found" and status 404, and the person stays signed in
    And Lin's Group Member record still exists

  @card:GRP-001 @api @op:Groups.removeMyGroupMember @guest @negative
  Scenario: Removing a member who is already gone is refused
    Given a Volunteer Group "Rivera Family" led by "Maria Rivera"
    And a Group Member record for "Carlos Rivera" that was deleted
    And Maria is signed in to the portal
    When Maria removes that Group Member record
    Then the call is refused with "PW_Error_Not_Found" and status 404

  @card:GRP-001 @api @op:Groups.getMyGroup @op:Groups.addMyGroupMembers @op:Groups.removeMyGroupMember @guest @negative @security
  Scenario: Groups groups refuses a missing, expired, or forged session
    Given a Volunteer Group "Rivera Family" led by "Maria Rivera" with member "Carlos Rivera"
    And Maria has a portal session that has expired, one that was revoked, and one with only the kiosk scope
    When each of getMyGroup, addMyGroupMembers, and removeMyGroupMember is called with each of these sessions
      | session                         |
      | none                            |
      | blank                           |
      | Maria's expired session         |
      | Maria's revoked session         |
      | a forged session key            |
      | a session without the self scope |
    Then every call is refused with "PW_Error_Not_Authorized" and status 401
    And no query runs before the refusal
    And no Contact or Group Member is created, changed, or deleted

  # ---------------------------------------------------------------------------------------------
  # GRP-002 Groups service: team days
  # ---------------------------------------------------------------------------------------------

  @card:GRP-002 @api @op:Groups.requestTeamDay @public
  Scenario: A company asks for a team day from the public form
    Given no session
    And no Team Day Request exists for "Acme Logistics"
    When someone sends the team day form for "Acme Logistics" from "Pat Morgan", "pat.morgan@example.com", for 12 people, any day from 30 to 37 days from today, with interests "Outdoor work is fine"
      """
      request = { companyName: "Acme Logistics", contactName: "Pat Morgan", contactEmail: "pat.morgan@example.com",
                  headcount: 12, earliestDate: <today+30>, latestDate: <today+37>, interests: "Outdoor work is fine" }
      Team Day Request = PW_Team_Day_Request__c (PW_Company_Name__c, PW_Requester_Name__c, PW_Requester_Email__c,
                         PW_Headcount__c, PW_Earliest_Date__c, PW_Latest_Date__c, PW_Interests__c, PW_Status__c)
      """
    Then a Team Day Request exists with Company Name "Acme Logistics", Requester Name "Pat Morgan", Requester Email "pat.morgan@example.com", Headcount 12, Interests "Outdoor work is fine", and Status "New"
    And its Earliest Date is 30 days from today and its Latest Date is 37 days from today
    And no Contact is created
    And a PW_Team_Day_Received email is queued to "pat.morgan@example.com"
    And a PW_Team_Day_New email is queued to the Help Email in Portwood Settings
    And the rate limit bucket for that email and IP counts one more request
    And the answer is accepted true with a thank-you messageKey, and holds no other fields

  @card:GRP-002 @api @op:Groups.requestTeamDay @public @negative
  Scenario: Request team day is refused when the email is not an email address
    Given no session
    When someone sends the team day form for "Acme Logistics" with contactEmail "pat at acme" and headcount 12
    Then the call is refused with "PW_Error_Validation" and status 400
    And no Team Day Request is created

  @card:GRP-002 @api @op:Groups.requestTeamDay @public @negative @security
  Scenario: Request team day is refused past the limit for one email and IP
    Given no session
    And Portwood Settings has Team Day Requests per Day 3, the default
    And 3 team day requests were already sent today from "pat.morgan@example.com"
    When someone sends the team day form again from "pat.morgan@example.com"
    Then the call is refused with "PW_Error_Rate_Limited" and status 429
    And no Team Day Request is created

  @card:GRP-002 @api @op:Groups.listTeamDayRequests
  Scenario: Team day requests for staff
    Given a coordinator
    And three Team Day Requests: "Acme Logistics" with Status "New", "Harbor Credit Union" with Status "Scheduled", and "Lincoln Bank" with Status "Declined"
    When the coordinator lists team day requests with statuses "New" and "Scheduled"
    Then the answer lists "Acme Logistics" with status "New" and "Harbor Credit Union" with status "Scheduled"
    And "Lincoln Bank" is not in the answer
    And each row has companyName, contactName, contactEmail, headcount, earliestDate, latestDate, interests, status, and closedDays

  @card:GRP-002 @api @op:Groups.listTeamDayRequests @negative @security
  Scenario: A user with no Portwood permission set sees no team day requests
    Given a user with none of the Admin, Coordinator, or ChapterCoordinator permission set groups
    And a Team Day Request "Acme Logistics" with Status "New"
    When that user lists team day requests with status "New"
    Then the call is refused with "PW_Error_Not_Authorized" before the service runs
    And the Team Day Request is unchanged

  @card:GRP-002 @api @op:Groups.listTeamDayRequests @bulk
  Scenario: List 200 team day requests in one call
    Given a coordinator
    And 200 Team Day Requests with Status "New" made by the factory
    When the coordinator lists team day requests with status "New"
    Then the answer lists 200 requests
    And the call stays within 2 SOQL queries, 0 DML statements, and 500 ms of CPU

  @card:GRP-002 @api @op:Groups.convertTeamDay
  Scenario: Turn a team day request into an event with a reserved block of spots
    Given a coordinator
    And a Program "Food Bank" that is Active, with a Role "Sorter"
    And a Team Day Request from "Acme Logistics" for 12 people with Status "New"
    When the coordinator turns the request into an event "Acme Team Day" in "Food Bank" for the role "Sorter", 30 days from today from 9:00 to 12:00, with 12 reserved spots
      """
      request = { requestId: <request>, eventName: "Acme Team Day", programId: <Food Bank>, roleId: <Sorter>,
                  startsAt: <today+30 09:00>, endsAt: <today+30 12:00>, reservedSpots: 12 }
      Event = PW_Event__c (PW_Program__c, PW_Start__c, PW_End__c, PW_Reserved_Spots__c, PW_Team_Day_Request__c)
      """
    Then an Event "Acme Team Day" exists in "Food Bank" with that Start and End, Reserved Spots 12, and Team Day Request set to the request
    And the request has Status "Scheduled", Event "Acme Team Day", and Company set to an Account "Acme Logistics" with Corporate Partner checked
    And a Volunteer Group "Acme Logistics" of Group Type "Company Team" exists with Account "Acme Logistics"
    And a Shift for the event exists with People Needed 12, made through ShiftGeneration.createShift
    And the answer has status "Scheduled" and eventId set to the new Event

  @card:GRP-002 @api @op:Groups.convertTeamDay @negative
  Scenario: Convert team day is refused for a request that was removed
    Given a coordinator
    And a Team Day Request from "Acme Logistics" that was deleted
    When the coordinator turns that request into an event "Acme Team Day"
    Then the call is refused with "PW_Error_Not_Found"
    And no Event is created

  @card:GRP-002 @api @op:Groups.convertTeamDay @negative
  Scenario: Convert team day is refused when the event ends before it starts
    Given a coordinator
    And a Team Day Request from "Acme Logistics" with Status "New"
    When the coordinator turns it into an event that starts at 12:00 and ends at 9:00 on the same day
    Then the call is refused with "PW_Error_Shf_Ends_Before_Start"
    And the request still has Status "New"
    And no Event is created

  @card:GRP-002 @api @op:Groups.convertTeamDay @negative
  Scenario: Convert team day is refused when the role is not in the program
    Given a coordinator
    And Programs "Food Bank" and "Youth Mentoring", and a Role "Tutor" in "Youth Mentoring"
    And a Team Day Request from "Acme Logistics" with Status "New"
    When the coordinator turns it into an event in "Food Bank" for the role "Tutor"
    Then the call is refused with "PW_Error_Validation"
    And no Event or Shift is created

  @card:GRP-002 @api @op:Groups.getPartnerReport
  Scenario: Hours by company and the matching amount each owes
    Given a coordinator
    And an Account "Acme Logistics" with Corporate Partner checked and Match per Hour 10.00
    And three volunteers whose Account is "Acme Logistics", with Approved Time Entries this month of 4, 6, and 10 hours
    And one more of their Time Entries this month of 5 hours with Status "Pending"
    And an Account "Harbor Credit Union" with Corporate Partner checked, Match per Hour 5.00, and one volunteer with an Approved Time Entry of 8 hours this month
    When the coordinator runs the partner report for this month
    Then the "Acme Logistics" row has volunteers 3, hours 20, matchingRate 10.00, and matchingAmount 200.00
    And the "Harbor Credit Union" row has volunteers 1, hours 8, matchingRate 5.00, and matchingAmount 40.00
    And the pending 5 hours are not counted

  @card:GRP-002 @api @op:Groups.getPartnerReport
  Scenario: The matching amount stops at the yearly match limit
    Given a coordinator
    And an Account "Acme Logistics" with Corporate Partner checked, Match per Hour 10.00, and Yearly Match Limit 150.00
    And its volunteers have 20 Approved hours this year
    When the coordinator runs the partner report for this year
    Then the "Acme Logistics" row has hours 20 and matchingAmount 150.00

  # ---------------------------------------------------------------------------------------------
  # GRP-003 Groups service: requirements
  # ---------------------------------------------------------------------------------------------

  @card:GRP-003 @api @op:Groups.saveServiceRequirement
  Scenario: Track court, school, or scholarship hours against a target
    Given a coordinator
    And a volunteer "Jordan Lee" with no Service Requirement
    When the coordinator saves a "School" requirement for Jordan of 40 hours due 60 days from today, with supervisor "Ms. Grant" at "grant@school.example.org"
      """
      draft = { contactId: <Jordan>, kind: "School", targetHours: 40, dueDate: <today+60>,
                supervisorName: "Ms. Grant", supervisorEmail: "grant@school.example.org" }
      Service Requirement = PW_Service_Requirement__c (PW_Contact__c, PW_Requirement_Type__c, PW_Target_Hours__c,
                            PW_Due_Date__c, PW_Supervisor_Name__c, PW_Supervisor_Email__c, PW_Status__c)
      """
    Then a Service Requirement exists for Jordan with Type "School", Target Hours 40, the Due Date 60 days from today, Supervisor Name "Ms. Grant", and Status "Active"
    And the answer has contactName "Jordan Lee", kind "School", targetHours 40, hoursDone 0, status "Active", pace "On Track", letterReady false, and no letter
    And the call stays within 3 SOQL queries and 1 DML statement

  @card:GRP-003 @api @op:Groups.saveServiceRequirement @negative
  Scenario: Save service requirement is refused with a target of zero hours
    Given a coordinator
    And a volunteer "Jordan Lee"
    When the coordinator saves a "Court Ordered" requirement for Jordan of 0 hours due 30 days from today
    Then the call is refused with "PW_Error_Validation"
    And no Service Requirement is created

  @card:GRP-003 @api @op:Groups.saveServiceRequirement @negative @security
  Scenario: A user with no Portwood permission set cannot save a service requirement
    Given a user with none of the Admin, Coordinator, or ChapterCoordinator permission set groups
    And a volunteer "Jordan Lee"
    When that user saves a "School" requirement for Jordan of 40 hours
    Then the call is refused with "PW_Error_Not_Authorized" before the service runs
    And no Service Requirement is created

  @card:GRP-003 @api @op:Groups.listServiceRequirements
  Scenario: Service requirements for volunteers, with progress
    Given a coordinator
    And "Jordan Lee" has a "School" requirement of 40 hours with Approved Time Entries of 10 and 20 hours and a Pending Time Entry of 5 hours tied to it
    And "Sam Patel" has a "Court Ordered" requirement of 20 hours with no hours yet
    When the coordinator lists the service requirements of Jordan and Sam
    Then Jordan's row has targetHours 40 and hoursDone 30
    And Sam's row has targetHours 20 and hoursDone 0
    And each row has contactName, kind, dueDate, status, and pace

  @card:GRP-003 @api @op:Groups.listServiceRequirements
  Scenario: A requirement's pace says whether the hours keep up with the time used
    Given a coordinator
    And "Jordan Lee" has a "School" requirement of 40 hours made 30 days ago and due 30 days from today, with 25 Approved hours
    And "Sam Patel" has a "Court Ordered" requirement of 40 hours made 30 days ago and due 30 days from today, with 10 Approved hours
    And "Ana Ruiz" has a "Scholarship" requirement of 20 hours with no due date and no hours
    When the coordinator lists the service requirements of Jordan, Sam, and Ana
    Then Jordan's pace is "On Track", because 25 is at least 40 times 30 / 60
    And Sam's pace is "Behind"
    And Ana's pace is "On Track", because there is no due date

  @card:GRP-003 @api @op:Groups.listServiceRequirements @negative
  Scenario: Listing service requirements for more than 200 people is refused
    Given a coordinator
    And 201 volunteers made by the factory
    When the coordinator lists the service requirements of all 201
    Then the call is refused with "PW_Error_Too_Many"

  @card:GRP-003 @api @op:Groups.listServiceRequirements @bulk
  Scenario: List the service requirements of 200 people in one call
    Given a coordinator
    And 200 volunteers, each with a "School" requirement of 40 hours and two Approved Time Entries of 5 hours tied to it
    When the coordinator lists the service requirements of all 200
    Then the answer lists 200 rows, each with hoursDone 10
    And the call stays within 3 SOQL queries, 0 DML statements, and 1000 ms of CPU

  @card:GRP-003 @api @op:Groups.listMyServiceRequirements @guest
  Scenario: The signed-in volunteer's service requirements and progress
    Given "Jordan Lee" has a "School" requirement of 40 hours with 30 Approved hours tied to it
    And "Sam Patel" has a "Court Ordered" requirement of 20 hours
    And Jordan is signed in to the portal
    When Jordan opens his required hours
    Then the answer lists one requirement: kind "School", targetHours 40, and hoursDone 30
    And Sam's requirement is not in the answer
    And the call stays within 3 SOQL queries and 0 DML statements

  @card:GRP-003 @api @op:Groups.requestVerificationLetter @guest
  Scenario: Make the signed verification letter through the document provider once the hours are met
    Given "Jordan Lee" has a "School" requirement of 40 hours with 40 Approved hours tied to it
    And a document provider is installed (a test PW_DocumentProvider that returns a PDF) and named in Portwood Settings, Document Provider
    And Jordan is signed in to the portal
    When Jordan asks for the verification letter for that requirement
    Then a ContentVersion file with the letter exists, linked to the requirement
    And the requirement's Letter File ID is that file and its Status is "Met"
    And the answer's requirement has status "Met", letterReady true, and no letter link
    And the answer's letter has a fileName ending in ".pdf", mimeType "application/pdf", and the PDF as contentBase64
    And asking again returns the same file without making a new one
    And the call stays within 5 SOQL queries and 2 DML statements

  @card:GRP-003 @api @op:Groups.requestVerificationLetter @guest @security
  Scenario: A letter asked for twice through the real portal site is saved once
    Given a volunteer "Ava Reed" with a portal session and a requirement whose hours are met and approved
    And a document provider is installed
    When Ava asks for the verification letter through the real portal site (the site's address and its API path)
    Then the answer is HTTP 200 with the letter
    When Ava asks for it again the same way
    Then the answer is HTTP 200 with the letter, and the requirement still has exactly one letter file

  @card:GRP-003 @api @op:Groups.requestVerificationLetter @guest @negative
  Scenario: Request verification letter is refused: The letter is ready only after the hours are met and approved
    Given "Jordan Lee" has a "School" requirement of 40 hours with 30 Approved hours and 10 Pending hours tied to it
    And a document provider is installed
    And Jordan is signed in to the portal
    When Jordan asks for the verification letter for that requirement
    Then the call is refused with "PW_Error_Grp_No_Letter_Yet" and status 400
    And no ContentVersion is created
    And the requirement's Letter File ID stays blank

  @card:GRP-003 @api @op:Groups.requestVerificationLetter @guest @negative
  Scenario: Request verification letter is refused when no document provider is installed
    Given "Jordan Lee" has a "School" requirement of 40 hours with 40 Approved hours tied to it
    And Portwood Settings has a blank Document Provider, so letters are off
    And Jordan is signed in to the portal
    When Jordan asks for the verification letter for that requirement
    Then the call is refused with "PW_Error_Rec_No_Document_Provider" and status 400
    And no ContentVersion is created

  @card:GRP-003 @api @op:Groups.requestVerificationLetter @guest @negative
  Scenario: Request verification letter is refused for a requirement that was removed
    Given "Jordan Lee" had a requirement that was deleted
    And Jordan is signed in to the portal
    When Jordan asks for the verification letter for that requirement
    Then the call is refused with "PW_Error_Not_Found" and status 404

  @card:GRP-003 @api @op:Groups.requestVerificationLetter @guest @negative @security
  Scenario: A volunteer cannot ask for the letter on someone else's requirement
    Given "Sam Patel" has a "Court Ordered" requirement of 20 hours with 20 Approved hours
    And a document provider is installed
    And "Jordan Lee" is signed in to the portal
    When Jordan asks for the verification letter for Sam's requirement
    Then the call is refused with "PW_Error_Not_Found" and status 404, and the person stays signed in
    And no ContentVersion is created
    And Sam's requirement is unchanged

  @card:GRP-003 @api @op:Groups.listMyServiceRequirements @op:Groups.requestVerificationLetter @guest @negative @security
  Scenario: Groups requirements refuses a missing, expired, or forged session
    Given "Jordan Lee" has a "School" requirement of 40 hours with 40 Approved hours
    And Jordan has a portal session that has expired, one that was revoked, and one with only the lead scope
    When each of listMyServiceRequirements and requestVerificationLetter is called with each of these sessions
      | session                          |
      | none                             |
      | blank                            |
      | Jordan's expired session         |
      | Jordan's revoked session         |
      | a forged session key             |
      | a session without the self scope |
    Then every call is refused with "PW_Error_Not_Authorized" and status 401
    And no query runs before the refusal
    And no ContentVersion is created

  # ---------------------------------------------------------------------------------------------
  # GRP-004 Manage groups and families (Console screen)
  # ---------------------------------------------------------------------------------------------

  @card:GRP-004 @api @ui @op:Groups.saveGroup @op:Groups.addMembers
  Scenario: A coordinator creates a family with three members
    Given a coordinator in the Console
    And adult volunteers "Maria Rivera" and "Carlos Rivera"
    When the coordinator opens Groups, clicks New Group, names it "Rivera Family", picks the type Family, adds Maria as leader, Carlos as member, and "Leo Rivera" born 15 years ago as a minor with Maria as guardian, and clicks Publish on the review step
    Then a Volunteer Group "Rivera Family" with Group Type "Family" exists
    And it has 3 Group Member records: Maria "Leader", Carlos "Member", and Leo "Minor"
    And the Groups list shows "Rivera Family" with 3 members

  @card:GRP-004 @api @ui @op:Groups.saveGroup
  Scenario: A group leader is named
    Given a coordinator in the Console
    And a Volunteer Group "Oak Street Neighbors" of Group Type "Community Group" with members "Ana Ruiz" and "Ben Cole" and no leader picked yet
    When the coordinator opens the group, picks Ana as the leader, and saves
    Then the group's Leader is Ana
    And Ana's Group Member record has Member Type "Leader"
    And the screen shows Ana as the leader, who can sign up members in the portal

  @card:GRP-004 @api @ui @op:Groups.addMembers
  Scenario: A person can be in more than one group
    Given a coordinator in the Console
    And "Ana Ruiz" is a member of "Rivera Family"
    And a Volunteer Group "Oak Street Neighbors"
    When the coordinator opens "Oak Street Neighbors", clicks Add member, picks Ana, and saves
    Then Ana has two Group Member records, one in each group
    And "Rivera Family" still lists Ana

  @card:GRP-004 @api @ui @op:Groups.addMembers @negative
  Scenario: The groups screen explains why a minor cannot be added
    Given a coordinator in the Console
    And a Volunteer Group "Northside High Key Club" with no guardian of "Leo Rivera" in it
    When the coordinator adds Leo, born 15 years ago, as a minor and saves
    Then the step shows the message for "PW_Error_Grp_Minor_Needs_Guardian" in plain words
    And Leo is not added to the group

  @card:GRP-004 @ui @a11y
  Scenario: The groups screen works by keyboard alone
    Given a coordinator in the Console with 200 Volunteer Groups made by the factory
    When the coordinator creates a group using only the keyboard
    Then every control is reached with Tab and shows a visible focus ring
    And the list of 200 groups is paged and sortable
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------------------------
  # GRP-005 Plan a company team day (Console screen)
  # ---------------------------------------------------------------------------------------------

  @card:GRP-005 @api @ui @op:Groups.listTeamDayRequests @op:Groups.convertTeamDay
  Scenario: A coordinator turns a request into a shift for 12 people
    Given a coordinator in the Console
    And a Program "Food Bank" that is Active
    And a Team Day Request from "Acme Logistics" for 12 people with Status "New"
    When the coordinator opens Events, clicks Team days, clicks the Acme request, picks 9:00 to 12:00 on 30 days from today in "Food Bank", and clicks Make shift
    Then the request shows Status "Scheduled"
    And an Event for Acme exists with Reserved Spots 12
    And a Shift for that event with People Needed 12 exists
    And the screen links to the new event

  @card:GRP-005 @api @ui @op:Groups.listTeamDayRequests
  Scenario: A request for a closed date is flagged
    Given a coordinator in the Console
    And a Closed Date 30 days from today for all locations, Reason "Holiday"
    And a Team Day Request from "Acme Logistics" whose dates run from 30 to 37 days from today
    When the coordinator opens the Team days list
    Then listTeamDayRequests gives the Acme request closedDays with 30 days from today and reason "Holiday"
    And the Acme request shows a flag that 30 days from today is a closed date ("Holiday")
    And the flag uses words and an icon, not color alone

  @card:GRP-005 @api @ui @op:Groups.getPartnerReport
  Scenario: The partner report shows hours by the team
    Given a coordinator in the Console
    And an Account "Acme Logistics" with Corporate Partner checked and Match per Hour 10.00
    And its three volunteers have 20 Approved hours this month
    When the coordinator opens Team days and clicks Partner report for this month
    Then the report shows "Acme Logistics" with 3 volunteers, 20 hours, and a matching amount of 200.00

  @card:GRP-005 @api @ui @op:Groups.convertTeamDay @negative
  Scenario: The team day screen explains a request that is gone
    Given a coordinator in the Console on the Team days list
    And the Acme request was deleted after the list loaded
    When the coordinator clicks Make shift for it
    Then the step says it could not find that request and to go back to the list and pick another (teamDays.wizard.gone)
    And when a request is deleted while its Make shift step is open, clicking Make shift shows the message for "PW_Error_Not_Found" in plain words
    And no Event is created

  @card:GRP-005 @ui @a11y
  Scenario: The team day screen works by keyboard alone
    Given a coordinator in the Console with 200 Team Day Requests made by the factory
    When the coordinator turns one request into a shift using only the keyboard
    Then every control is reached with Tab and shows a visible focus ring
    And the list of 200 requests is paged and sortable
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------------------------
  # GRP-006 Track required service hours (Console screen)
  # ---------------------------------------------------------------------------------------------

  @card:GRP-006 @api @ui @op:Groups.saveServiceRequirement
  Scenario: A coordinator sets a 40-hour school target
    Given a coordinator in the Console
    And a volunteer "Jordan Lee"
    When the coordinator opens Groups, clicks Required hours, clicks New, picks Jordan, the type School, 40 hours, and a due date 60 days from today, and clicks Publish on the review step
    Then a Service Requirement for Jordan with Type "School" and Target Hours 40 exists
    And the Required hours list shows Jordan at 0 of 40 hours

  @card:GRP-006 @api @ui @op:Groups.listServiceRequirements
  Scenario: Progress counts only approved hours
    Given a coordinator in the Console
    And "Jordan Lee" has a "School" requirement of 40 hours with Approved Time Entries of 10 and 20 hours and a Pending Time Entry of 5 hours tied to it
    When the coordinator opens the Required hours list
    Then Jordan's row shows 30 of 40 hours
    And the pending 5 hours are not counted

  @card:GRP-006 @api @ui @op:Groups.listServiceRequirements
  Scenario: A finished requirement shows as met
    Given a coordinator in the Console
    And "Sam Patel" has a "Court Ordered" requirement of 20 hours with 22 Approved hours tied to it
    When the coordinator opens the Required hours list
    Then Sam's row shows status "Met" in words and with an icon

  @card:GRP-006 @api @ui @op:Groups.saveServiceRequirement @negative
  Scenario: The required hours screen explains a missing target
    Given a coordinator in the Console
    When the coordinator makes a new requirement for "Jordan Lee" with no target hours and clicks the blue button
    Then the step shows the message for "PW_Error_Validation" in plain words next to Target Hours
    And no Service Requirement is created

  @card:GRP-006 @ui @a11y
  Scenario: The required hours screen works by keyboard alone
    Given a coordinator in the Console with 200 Service Requirements made by the factory
    When the coordinator makes a requirement using only the keyboard
    Then every control is reached with Tab and shows a visible focus ring
    And the list of 200 requirements is paged and sortable
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------------------------
  # GRP-007 Sign up your group or family (portal page)
  # ---------------------------------------------------------------------------------------------

  @card:GRP-007 @api @ui @op:Groups.getMyGroup @op:Groups.addMyGroupMembers @guest
  Scenario: A leader adds a family member
    Given a Volunteer Group "Rivera Family" led by "Maria Rivera"
    And Maria is signed in to the portal
    When Maria clicks My group, clicks Add member, enters "Leo Rivera" born 15 years ago as a minor, and saves
    Then the page lists Leo as a minor whose waiver is not signed yet
    And a Contact "Leo Rivera" with Guardian Maria and a Group Member record with Member Type "Minor" exist

  @card:GRP-007 @api @ui @op:Groups.requestTeamDay @guest @public
  Scenario: A leader asks for a team day for 12 people
    Given a Volunteer Group "Acme Logistics Team" of Group Type "Company Team" led by "Pat Morgan"
    And Pat is signed in to the portal
    When Pat clicks My group, clicks Ask for a team day, enters "Acme Logistics", 12 people, and two dates 30 and 37 days from today, and sends it
    Then the page thanks Pat and says a coordinator will be in touch
    And a Team Day Request for "Acme Logistics" with Headcount 12 and Status "New" exists
    And the request body sent no session field

  @card:GRP-007 @api @ui @op:Groups.getMyGroup @guest @negative
  Scenario: A member who is not a leader cannot add people
    Given a Volunteer Group "Rivera Family" led by "Maria Rivera" with member "Carlos Rivera"
    And Carlos is signed in to the portal
    When Carlos clicks My group
    Then the page shows the message for "PW_Error_Grp_Not_Leader" in plain words
    And there is no Add member button

  @card:GRP-007 @api @ui @op:Groups.addMyGroupMembers @guest @negative
  Scenario: The my group page explains that a child under 13 is added as a minor
    Given a Volunteer Group "Rivera Family" led by "Maria Rivera"
    And Maria is signed in to the portal
    When Maria adds "Sofia Rivera" born 10 years ago as a member with an email address
    Then the step shows the message for "PW_Error_Grp_Too_Young" in plain words
    And Sofia is not added

  @card:GRP-007 @ui @guest @negative @security
  Scenario: The my group page sends a person with no session to Sign in
    Given no session is stored in the browser
    When someone opens the My group page
    Then the Sign in page shows
    And no signed-in operation is called
    And when a later call answers 401, the stored session is cleared and Sign in shows
    And the session never appears in a URL or a log line

  @card:GRP-007 @ui @guest @a11y
  Scenario: The my group page works by keyboard, on a small phone, and zoomed in
    Given a Volunteer Group "Rivera Family" led by "Maria Rivera" with 20 members
    And Maria is signed in to the portal
    When Maria adds a member using only the keyboard, at 320 px wide and at 200% zoom
    Then every control is reached with Tab and shows a visible focus ring
    And nothing needs sideways scrolling
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------------------------
  # GRP-008 Track hours for school or court (portal page)
  # ---------------------------------------------------------------------------------------------

  @card:GRP-008 @api @ui @op:Groups.listMyServiceRequirements @guest
  Scenario: A student sees 30 of 40 hours done
    Given "Jordan Lee" has a "School" requirement of 40 hours with 30 Approved hours tied to it
    And Jordan is signed in to the portal
    When Jordan clicks Required hours
    Then the page shows 30 of 40 hours done, with a progress bar that also says it in words
    And the Ask for a letter button is not offered

  @card:GRP-008 @api @ui @op:Groups.listMyServiceRequirements @op:Groups.requestVerificationLetter @guest
  Scenario: A finished requirement can ask for a letter
    Given "Jordan Lee" has a "School" requirement of 40 hours with 40 Approved hours tied to it
    And a document provider is installed
    And Jordan is signed in to the portal
    When Jordan clicks Required hours and taps Ask for a letter
    Then the page saves the letter PDF from the answer and shows a Download letter button to save it again
    And the requirement shows status "Met"

  @card:GRP-008 @api @ui @op:Groups.requestVerificationLetter @guest @negative
  Scenario: A letter request before the target is met is refused
    Given "Jordan Lee" has a "School" requirement of 40 hours with 30 Approved and 10 Pending hours
    And Jordan is signed in to the portal with the Required hours page open
    When the letter request is sent for that requirement anyway, as from a page loaded before the hours changed
    Then the page shows the message for "PW_Error_Grp_No_Letter_Yet" in plain words
    And no Download letter button appears

  @card:GRP-008 @api @ui @op:Groups.requestVerificationLetter @guest @negative
  Scenario: The required hours page explains a missing document provider
    Given "Jordan Lee" has a "School" requirement of 40 hours with 40 Approved hours
    And no document provider is installed
    And Jordan is signed in to the portal
    When Jordan taps Ask for a letter
    Then the page shows the message for "PW_Error_Rec_No_Document_Provider" in plain words

  @card:GRP-008 @ui @guest @negative @security
  Scenario: The required hours page sends a person with no session to Sign in
    Given no session is stored in the browser
    When someone opens the Required hours page
    Then the Sign in page shows
    And no signed-in operation is called
    And when a later call answers 401, the stored session is cleared and Sign in shows
    And the session never appears in a URL or a log line

  @card:GRP-008 @ui @guest @a11y
  Scenario: The required hours page works by keyboard, on a small phone, and zoomed in
    Given "Jordan Lee" has 3 service requirements
    And Jordan is signed in to the portal
    When Jordan asks for a letter using only the keyboard, at 320 px wide and at 200% zoom
    Then every control is reached with Tab and shows a visible focus ring
    And nothing needs sideways scrolling
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------------------------
  # GRP-009 Add members from a group record (LWC)
  # ---------------------------------------------------------------------------------------------

  @card:GRP-009 @api @ui @op:Groups.addMembers
  Scenario: A coordinator adds two members
    Given a coordinator
    And a Volunteer Group record "Acme Logistics Team" with no members but its leader
    And volunteers "Ana Ruiz" and "Ben Cole"
    When the coordinator opens the group record, clicks Add in the group members card, picks Ana and Ben, and saves
    Then the card lists Ana and Ben as members
    And each has a Group Member record in the group with Member Type "Member"

  @card:GRP-009 @api @ui @op:Groups.getPartnerReport
  Scenario: The partner report opens for the company
    Given a coordinator
    And an Account "Acme Logistics" with Corporate Partner checked and Match per Hour 10.00
    And its volunteers have 20 Approved hours this year
    When the coordinator opens the Acme Logistics account record and clicks Partner report in the card
    Then the card shows the "Acme Logistics" row only, with 20 hours and a matching amount of 200.00
    And an Open in Console link goes to the Team days partner report

  @card:GRP-009 @api @ui @op:Groups.addMembers
  Scenario: A member already in the group is not added twice
    Given a coordinator
    And "Ana Ruiz" is already a member of "Acme Logistics Team"
    When the coordinator adds Ana to the group again from the group members card
    Then Ana still has exactly one Group Member record in the group
    And the card lists Ana once

  @card:GRP-009 @api @ui @op:Groups.addMembers @negative
  Scenario: The group members card explains why a minor cannot be added
    Given a coordinator
    And a Volunteer Group record "Northside High Key Club" with no guardian of "Leo Rivera" in it
    When the coordinator adds Leo as a minor from the group members card
    Then the card shows the message for "PW_Error_Grp_Minor_Needs_Guardian" in plain words
    And Leo is not added

  @card:GRP-009 @ui @a11y
  Scenario: The group members card works by keyboard alone
    Given a coordinator
    And a Volunteer Group record with 200 members made by the factory
    When the coordinator pages through the members and adds one using only the keyboard
    Then every control is reached with Tab and shows a visible focus ring
    And the Jest accessibility check finds no violations

  # ---------------------------------------------------------------------------------------------
  # GRP-011 Groups service: list groups and open one (A22)
  # ---------------------------------------------------------------------------------------------

  @card:GRP-011 @api @op:Groups.listGroups
  Scenario: Staff list groups with their member counts
    Given a coordinator
    And groups "Rivera Family" with 4 members, "Acme Team" with 12 members, and "Book Club" with no leader and 2 members
    When the coordinator lists groups sorted by Largest
    Then the answer has "Acme Team" (12), "Rivera Family" (4), then "Book Club" (2)
    And "Book Club" has a blank leader name

  @card:GRP-011 @api @op:Groups.getGroup
  Scenario: Staff open a group with its members
    Given a coordinator
    And a group "Rivera Family" led by "Maria Rivera", with members "Leo Rivera" (a minor whose waiver is current) and "Ana Rivera" (no waiver)
    When the coordinator opens "Rivera Family"
    Then the answer has details for "Rivera Family" with memberCount 3
    And the members are Maria (Leader), Leo (Minor, waiverCurrent true), and Ana (Member, waiverCurrent false)

  @card:GRP-011 @api @op:Groups.getGroup @negative
  Scenario: Opening a group that is gone answers Not Found
    Given a coordinator
    And a group "Old Team" that was deleted
    When the coordinator opens "Old Team" by its Id
    Then the call is refused with "PW_Error_Not_Found" and status 404

  @card:GRP-011 @api @op:Groups.listGroups @bulk
  Scenario: List 200 groups in one call
    Given a coordinator
    And 200 active groups made by the factory
    When the coordinator lists groups sorted by Name
    Then the answer has 200 groups in name order
    And the call stays within 2 SOQL queries, 0 DML statements, and 1500 ms of CPU

  @card:GRP-012 @api @op:Groups.recalculateGroupHours @system
  Scenario: Each night, add up each group's hours from its members
    Given a group "Acme Team" whose members have Hours This Year 10, 5.5, and blank
    And a group "Book Club" with no members
    When the nightly PW_GroupHoursRollupJob runs after the Contact hours roll-up
    Then "Acme Team" has Hours This Year 15.5 and "Book Club" has 0
    And the answer counts only the groups whose Hours This Year changed

  @card:GRP-012 @api @op:Groups.listGroups @bulk
  Scenario: The group list reads each group's hours without reading its members
    Given a coordinator
    And 200 active groups with 25 members each, with Hours This Year added up
    When the coordinator lists groups sorted by Name
    Then each group's hoursThisYear is its Hours This Year
    And the call reads no Group Member rows and stays within 2 SOQL queries and 2001 rows

  @card:GRP-012 @api @op:Groups.recalculateGroupHours @system @bulk
  Scenario: Add up hours for 200 groups in one call
    Given 200 groups made by the factory with 5 members each
    When the group roll-up runs for all 200
    Then every group's Hours This Year is the sum of its members' Hours This Year
    And the call stays within 2 SOQL queries, 1 DML statement, and 2000 ms of CPU

  @card:GRP-012 @api @op:Groups.recalculateGroupHours @system @negative
  Scenario: The group roll-up refuses more than 200 groups
    When the group roll-up runs for 201 group Ids
    Then the call is refused with "PW_Error_Too_Many"
    And no group changes

  @card:GRP-013 @api @op:Groups.saveGroup
  Scenario: Save a group without a leader
    Given a coordinator
    And an adult volunteer "Maria Rivera"
    When the coordinator saves a group named "Book Club" of kind "Community Group" with no leader
      """
      draft = { name: "Book Club", kind: "Community Group" }
      """
    Then a Volunteer Group "Book Club" exists with a blank Leader and no Group Member records
    And the answer has a blank leaderName and memberCount 0
    And saving "Book Club" again with Maria as the leader adds her as a Group Member with Member Type "Leader"

  @card:GRP-009 @ui @op:Groups.getGroup
  Scenario: The members card lists everyone in the group, before and after a save
    Given a coordinator
    And a Volunteer Group record "Rivera Family" with members "Maria Rivera" (Leader) and "Leo Rivera" (Minor)
    And a volunteer "Ana Ruiz"
    When the coordinator opens the group record
    Then the group members card lists Maria and Leo
    When the coordinator clicks Add, picks Ana, and saves
    Then the card lists Maria, Leo, and Ana

  @card:GRP-014 @api @op:Groups.removeMembers
  Scenario: Staff take members out of a group from its record
    Given a coordinator
    And a group "Acme Team" led by "Pat Morgan", with members "Ana Ruiz" and "Ben Cole"
    When the coordinator takes Ana and Pat out of the group
    Then each gets a successful result and their Group Member records are gone
    And their Contacts stay
    And "Acme Team" has a blank Leader, and Ben is still a member

  @card:GRP-014 @api @op:Groups.removeMembers @negative
  Scenario: Taking out the last adult of a group with a minor is refused for that member
    Given a coordinator
    And a group "Rivera Family" whose only members are "Maria Rivera" (Leader) and "Leo Rivera" (Minor)
    When the coordinator takes Maria out of the group
    Then Maria's result is refused with "PW_Error_Grp_Minor_Needs_Guardian"
    And Maria is still a member

  @card:GRP-014 @api @op:Groups.removeMembers @bulk
  Scenario: Take 200 members out of groups in one call
    Given a coordinator
    And 200 Group Members made by the factory, none of them a group's last adult with a minor
    When the coordinator takes all 200 out
    Then there are 200 successful results
    And the call stays within 2 SOQL queries, 2 DML statements, and 1000 ms of CPU

  @card:GRP-015 @ui @op:Groups.removeMembers
  Scenario: A coordinator takes a member out from the group record
    Given a coordinator
    And a Volunteer Group record "Acme Team" with members "Ana Ruiz" and "Ben Cole"
    When the coordinator opens the group record, clicks Take out beside Ana, and confirms
    Then the group members card lists Ben only
    And Ana's person record still exists

  @card:GRP-016 @ui
  Scenario: After a save the Person picker starts empty
    Given Casey Coordinator is on the Group page of "Saturday Crew"
    When Casey picks "Ana Ruiz" as a Member, presses Add to list, then Save
    Then Ana is in the members list, the Person picker is empty, and Part is Member
    And the card's first line says how to add people and how to take them out

  @card:GRP-016 @ui
  Scenario: The members card speaks Spanish to a Spanish speaker
    Given a coordinator whose language is Spanish opens the Group page of "Saturday Crew"
    Then the members card shows its words in Spanish, Take out included

  # ---------------------------------------------------------------------------------------------
  # GRP-017 Portal leaders cannot take an email, make a minor a guardian, or tell which Ids exist (A46)
  # ---------------------------------------------------------------------------------------------

  @card:GRP-017 @api @op:Groups.addMyGroupMembers @guest @negative @security
  Scenario: A group leader cannot add a new person with an email another volunteer uses
    Given a Volunteer Group "Rivera Family" led by "Maria Rivera"
    And a volunteer "Ana Ruiz" with email "ana.ruiz@example.org" who is in no group Maria leads
    And Maria is signed in to the portal
    When Maria adds a new person "Ana Ruiz", born 30 years ago, with email " Ana.Ruiz@Example.org " and role "Member"
    Then the call is refused with "PW_Error_Grp_Email_Taken" and status 400
    And only Ana's own Contact has the email "ana.ruiz@example.org"
    And a sign-in link asked for "ana.ruiz@example.org" signs in to Ana's own Contact

  @card:GRP-017 @api @op:Groups.addMyGroupMembers @guest @negative @security
  Scenario: Asking about emails through Add member stops after 5 a day
    Given a Volunteer Group "Rivera Family" led by "Maria Rivera"
    And 6 volunteers whose emails Maria has guessed
    And Maria is signed in to the portal
    When Maria adds a new person with each of the 6 emails, one call each
    Then the first 5 calls are refused with "PW_Error_Grp_Email_Taken"
    And the 6th is refused with "PW_Error_Rate_Limited" and status 429
    And for the rest of the day a call that adds a new person with an unused email is refused with "PW_Error_Rate_Limited" too

  @card:GRP-017 @api @op:Groups.addMyGroupMembers @guest @negative @security
  Scenario: A group leader who is a minor is not made the guardian of a child they add
    Given Portwood Settings has Age Needing a Guardian 18
    And a Volunteer Group "Young Family" led by "Tess Young", born 15 years ago
    And Tess is signed in to the portal
    When Tess adds "Kit Young", born 6 years ago, with role "Minor"
    Then the call is refused with "PW_Error_Grp_Minor_Needs_Guardian" and status 400
    And no Contact "Kit Young" is created
    And no Contact has Tess as Guardian

  @card:GRP-017 @api @op:Groups.addMyGroupMembers @guest
  Scenario: A parent with no birthdate on file is still made the guardian of a child they add
    Given Portwood Settings has Age Needing a Guardian 18
    And a Volunteer Group "Rivera Family" led by "Maria Rivera", who has no Birthdate and no Guardian
    And Maria is signed in to the portal
    When Maria adds "Leo Rivera", born 15 years ago, with role "Minor"
    Then a new Contact "Leo Rivera" exists with Guardian Maria
    And Leo has a Group Member record in "Rivera Family" with Member Type "Minor"

  @card:GRP-017 @api @op:Groups.addMyGroupMembers @op:Groups.removeMyGroupMember @guest @negative @security
  Scenario: Another family's Ids look the same as missing ones and keep the leader signed in
    Given a Volunteer Group "Rivera Family" led by "Maria Rivera"
    And a Volunteer Group "Chen Family" led by "Wei Chen" with member "Lin Chen"
    And a Group Member record of "Rivera Family" that was deleted
    And Maria is signed in to the portal
    When Maria adds Lin by her Contact Id, removes Lin's Group Member record, and removes the deleted Group Member record
    Then each call is refused with "PW_Error_Not_Found", status 404, and the same message
    And Maria's session still works
    And nothing in "Chen Family" changes

  @card:GRP-017 @api @op:Groups.saveGroup @op:Groups.addMembers @negative @security
  Scenario: Staff get Not Found for a group or person they cannot see
    Given a Chapter Coordinator of the "North" chapter
    And a Volunteer Group "South Crew" and a volunteer "Sam South" that sharing hides from them
    When they save a group "North Crew" with Sam as the leader, add Sam to a North group, and add a North volunteer to "South Crew"
    Then each call is refused with "PW_Error_Not_Found"
    And no Volunteer Group or Group Member is created

  # ---------------------------------------------------------------------------------------------
  # GRP-018 Portal age and role rules, limits, and the leader's member type (A46)
  # ---------------------------------------------------------------------------------------------

  @card:GRP-018 @api @op:Groups.addMyGroupMembers @guest @negative
  Scenario: A group leader must give a birthdate for each new person
    Given a Volunteer Group "Rivera Family" led by "Maria Rivera"
    And Maria is signed in to the portal
    When Maria adds a new person "Sofia Rivera" with role "Member" and no birthdate
    Then the call is refused with "PW_Error_Grp_Birthdate_Needed" and status 400
    And no Contact "Sofia Rivera" is created

  @card:GRP-018 @api @op:Groups.addMyGroupMembers @guest @negative @security
  Scenario: A group leader cannot add someone as a Leader
    Given a Volunteer Group "Rivera Family" led by "Maria Rivera"
    And Maria is signed in to the portal
    When Maria adds a new person "Ben Cole", born 30 years ago, with role "Leader"
    Then the call is refused with "PW_Error_Validation" and status 400
    And no Contact "Ben Cole" is created

  @card:GRP-018 @api @op:Groups.addMyGroupMembers @guest @negative @security
  Scenario: A group leader who makes new people more than 10 times a day is told to wait
    Given a Volunteer Group "Harbor Credit Union Crew" led by "Pat Morgan", who manages a household with "Kim Morgan"
    And Pat has made new people in 10 calls today
    And Pat is signed in to the portal
    When Pat adds a new person "Ben Cole", born 30 years ago, with role "Member"
    Then the call is refused with "PW_Error_Rate_Limited" and status 429
    And a call that adds Kim by her Contact Id still works

  @card:GRP-018 @api @op:Groups.getMyGroup @guest @bulk
  Scenario: A group of 250 answers its first 200 members and counts them all
    Given a Volunteer Group "Harbor Credit Union Crew" led by "Pat Morgan" with 249 other members made by the factory
    And Pat is signed in to the portal
    When Pat opens his group
    Then the answer lists 200 members, Pat first, then by name
    And details.memberCount is 250
    And details.hoursThisYear is the group's Hours This Year, which covers all 250 members
    And the call stays within 4 SOQL queries

  @card:GRP-018 @api @op:Groups.saveGroup
  Scenario: Picking a member as the group's leader makes them the Leader member
    Given a coordinator
    And a Volunteer Group "Rivera Family" led by "Maria Rivera" with member "Carlos Rivera" of Member Type "Member"
    When the coordinator saves "Rivera Family" with Carlos as the leader
    Then Carlos's Group Member record has Member Type "Leader"
    And Maria's Group Member record has Member Type "Member"
    And the group still has 2 Group Member records
    And the call stays within 3 SOQL queries and 2 DML statements

  # ---------------------------------------------------------------------------------------------
  # GRP-019 Someone else's requirement is Not Found, and a finished one shows as Met (A46)
  # ---------------------------------------------------------------------------------------------

  @card:GRP-019 @api @op:Groups.listServiceRequirements
  Scenario: A requirement whose approved hours reach its target answers Met
    Given a coordinator
    And "Sam Patel" has a "Court Ordered" requirement of 20 hours, saved with Status "Active", with 22 Approved hours tied to it
    When the coordinator lists Sam's service requirements
    Then the requirement answers status "Met", letterReady true, and no pace
    And its saved Status is still "Active" until the letter is made

  @card:GRP-019 @api @op:Groups.listServiceRequirements
  Scenario: A requirement past its due date short of its target answers Overdue
    Given a coordinator
    And "Jordan Lee" has a "School" requirement of 40 hours due yesterday with 12 Approved hours
    And a "Scholarship" requirement of 10 hours saved with Status "Closed" with 2 Approved hours
    When the coordinator lists Jordan's service requirements
    Then the first answers status "Overdue" with no pace, and the second "Closed"

  @card:GRP-019 @api @op:Groups.requestVerificationLetter @guest @negative @security
  Scenario: Someone else's requirement looks the same as a missing one and keeps the volunteer signed in
    Given "Sam Patel" has a "Court Ordered" requirement of 20 hours with 20 Approved hours
    And a requirement of Jordan's that was deleted
    And a document provider is installed
    And "Jordan Lee" is signed in to the portal
    When Jordan asks for the verification letter for Sam's requirement and for the deleted one
    Then both calls are refused with "PW_Error_Not_Found", status 404, and the same message
    And Jordan's session still works
    And no ContentVersion is created

  # ---------------------------------------------------------------------------------------------
  # GRP-020 The group record page and a company page with the group members card (A46)
  # ---------------------------------------------------------------------------------------------

  @card:GRP-020 @api @ui
  Scenario: A group record shows the Members card once its page is active
    Given an admin has made "Portwood Volunteer Group" (PW_Volunteer_Group_Record_Page) the org default for Volunteer Group
    And a coordinator
    And a Volunteer Group "Rivera Family" led by "Maria Rivera"
    When the coordinator opens "Rivera Family"
    Then the page shows the Portwood Group Members card listing Maria

  @card:GRP-020 @api @ui
  Scenario: A company record shows partner hours on the Members card
    Given an admin has given Account the "Portwood Company" page (PW_Partner_Account_Record_Page)
    And a company Account "Acme Logistics" with the Volunteer Group "Acme Logistics Team"
    When a coordinator opens "Acme Logistics"
    Then the page shows the Portwood Group Members card with this year's partner hours and match
