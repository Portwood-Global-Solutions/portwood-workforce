# Acceptance scenarios for the Matching module (MAT).
# Contract: score/contracts/matching.yaml. Cards: score/tasks/mat.yaml.
# Tags and step conventions: score/acceptance/README.md.

@module:mat
Feature: Matching people to shifts, and skills and availability
  Portwood ranks volunteers for a shift by skills, availability, distance, reliability, and how
  recently they served. The scoring is plain rules, never AI. A coordinator invites the best
  people, and the first one to say yes gets the spot. Volunteers tell Portwood their skills and
  when they are free, and the portal suggests shifts that fit them.

  # ---------------------------------------------------------------------------
  # MAT-001: Ranking part (PW_MatchingRankingService)
  # ---------------------------------------------------------------------------

  @card:MAT-001 @api @op:Matching.rankCandidates
  Scenario: Rank eligible, free volunteers for a shift (the Fill a shift panel)
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And these active volunteers:
      | name      | Volunteer Skill (PW_Volunteer_Skill__c) | Availability (PW_Availability__c) | Shifts Completed | Last Shift Date |
      | Ava Reed  | Forklift, Expert                        | Saturday 08:00 to 13:00           | 20               | 14 days ago     |
      | Ben Ortiz | Forklift, Beginner                      | Saturday 08:00 to 13:00           | 2                | 200 days ago    |
      | Cy Lane   | none                                    | Monday 18:00 to 21:00             | 0                |                 |
    And "Dee Park" is an active volunteer who already has a Confirmed Assignment on another Shift next Saturday from 10:00 to 11:00
    When "Casey Coordinator" calls Matching.rankCandidates with:
      """json
      { "shiftId": "{Shift Saturday Delivery}", "limitCount": 10 }
      """
    Then the call succeeds and returns MatchCandidates in this order:
      | name      | eligible |
      | Ava Reed  | true     |
      | Ben Ortiz | true     |
      | Cy Lane   | true     |
    And each MatchCandidate has score equal to the sum of skillScore, availabilityScore, distanceScore, reliabilityScore, and recencyScore
    And "Ava Reed" has a higher skillScore and recencyScore than "Ben Ortiz"
    And "Dee Park" is not returned
    And no record was saved

  @card:MAT-001 @api @op:Matching.rankCandidates
  Scenario: Ranking gives the same answer every time
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And 5 active volunteers with Skill "Forklift" and Saturday morning Availability
    When "Casey Coordinator" calls Matching.rankCandidates for Shift "Saturday Delivery" with limitCount 5 three times
    Then all three answers list the same people in the same order with the same scores

  @card:MAT-001 @api @op:Matching.rankCandidates @negative
  Scenario: Rank candidates is refused for a shift that does not exist
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    When "Casey Coordinator" calls Matching.rankCandidates with the Id of a deleted Shift and limitCount 10
    Then the call is refused with "PW_Error_Not_Found"

  @card:MAT-001 @api @op:Matching.rankCandidates @negative
  Scenario: Rank candidates is refused for a bad limit
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And these cases, each tried on its own:
      | limit |
      | 0     |
      | -5    |
      | 201   |
    When "Casey Coordinator" calls Matching.rankCandidates for Shift "Saturday Delivery" with limitCount the case's limit
    Then the call is refused with "PW_Error_Validation"

  @card:MAT-001 @api @op:Matching.rankCandidates @negative @security
  Scenario: Rank candidates runs in user mode
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Una Unlisted" with no Portwood permission set
    And 5 active volunteers with Skill "Forklift"
    When "Una Unlisted" calls Matching.rankCandidates for Shift "Saturday Delivery" with limitCount 10
    Then the call returns no candidates or is refused
    And no record was saved

  @card:MAT-001 @api @op:Matching.rankCandidates @op:Matching.scoreForShift @system
  Scenario: Score given volunteers for a shift, for coverage waves and auto-fill
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And active volunteers "Ava Reed" with Skill "Forklift" and "Cy Lane" with no skills
    When the system calls Matching.scoreForShift with:
      """json
      { "shiftId": "{Shift Saturday Delivery}", "contactIds": ["{Contact Ava Reed}", "{Contact Cy Lane}"] }
      """
    Then the call returns 2 MatchCandidates, one for each Contact asked about
    And the scores match what Matching.rankCandidates gives the same two people for Shift "Saturday Delivery"

  @card:MAT-001 @api @op:Matching.scoreForShift @system @negative
  Scenario: Score for shift is refused for more than 200 people
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And 201 active volunteers
    When the system calls Matching.scoreForShift for Shift "Saturday Delivery" with all 201 Contact Ids
    Then the call is refused with "PW_Error_Too_Many"

  @card:MAT-001 @api @op:Matching.scoreForShift @system @negative
  Scenario: Score for shift is refused for a shift that does not exist
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    When the system calls Matching.scoreForShift with the Id of a deleted Shift and one Contact Id
    Then the call is refused with "PW_Error_Not_Found"

  @card:MAT-001 @api @op:Matching.scoreForShift @system @bulk
  Scenario: Score 200 volunteers for one shift in one call
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And 200 active volunteers, each with Skill "Forklift" and 2 Availability rows
    When the system calls Matching.scoreForShift for Shift "Saturday Delivery" with all 200 Contact Ids
    Then the call returns 200 MatchCandidates
    And the call uses at most 7 SOQL queries, 0 DML statements, and 4000 ms of CPU

  @card:MAT-001 @api @op:Matching.inviteCandidates
  Scenario: Email chosen volunteers a one-click invite; the first yes takes the spot
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And active volunteers "Ava Reed", "Ben Ortiz", and "Cy Lane", each with an email address
    When "Casey Coordinator" calls Matching.inviteCandidates with:
      """json
      {
        "invite": {
          "shiftId": "{Shift Saturday Delivery}",
          "contactIds": ["{Contact Ava Reed}", "{Contact Ben Ortiz}", "{Contact Cy Lane}"],
          "personalNote": "We need drivers this Saturday."
        }
      }
      """
    Then the call succeeds and returns an InviteResult with invited 3 and skipped 0
    And a Message with Channel "Email" is logged for "Ava Reed", "Ben Ortiz", and "Cy Lane" with Related Record ID set to Shift "Saturday Delivery"
    And no Assignment is created on Shift "Saturday Delivery"

  @card:MAT-001 @api @op:Matching.inviteCandidates
  Scenario: Invites skip people with no email address
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And an active volunteer "Ava Reed" with an email address
    And an active volunteer "Ned Nomail" with no email address
    When "Casey Coordinator" calls Matching.inviteCandidates for Shift "Saturday Delivery" with "Ava Reed" and "Ned Nomail"
    Then the call returns an InviteResult with invited 1 and skipped 1
    And no Message is logged for "Ned Nomail"

  @card:MAT-001 @api @op:Matching.inviteCandidates @negative
  Scenario: Invite candidates is refused when the shift is full
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And Shift "Saturday Delivery" has 3 Confirmed Assignments and People Needed 3
    When "Casey Coordinator" calls Matching.inviteCandidates for Shift "Saturday Delivery" with one active volunteer
    Then the call is refused with "PW_Error_Asg_Shift_Full"
    And no Message is logged

  @card:MAT-001 @api @op:Matching.inviteCandidates @negative
  Scenario: Invite candidates is refused for a shift that does not exist
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    When "Casey Coordinator" calls Matching.inviteCandidates with the Id of a deleted Shift and one active volunteer
    Then the call is refused with "PW_Error_Not_Found"

  @card:MAT-001 @api @op:Matching.inviteCandidates @negative
  Scenario: Invite candidates is refused for more than 200 people
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And 201 active volunteers
    When "Casey Coordinator" calls Matching.inviteCandidates for Shift "Saturday Delivery" with all 201 Contact Ids
    Then the call is refused with "PW_Error_Too_Many"

  @card:MAT-001 @api @op:Matching.acceptInvite @public
  Scenario: Take the spot from an invite link; later yeses get a thank-you and other shifts
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And Shift "Saturday Delivery" has 2 Confirmed Assignments and People Needed 3
    And "Ava Reed" and "Ben Ortiz" were invited to Shift "Saturday Delivery" and each got an invite link
    And "Ava Reed" is eligible for Shift "Saturday Delivery"
    When "Ava Reed"'s invite key is posted to portwood/v1/matching/acceptInvite with no session:
      """json
      { "inviteKey": "{invite key for Ava Reed}" }
      """
    Then the answer is HTTP 200 with an AssignmentResult whose status is "Confirmed"
    And "Ava Reed" has an Assignment (PW_Assignment__c) on Shift "Saturday Delivery" with Status "Confirmed"
    And an "Assignment Changed" event (PW_Assignment_Changed__e) is published with Person ID "Ava Reed" and New Status "Confirmed"
    And the answer holds only the AssignmentResult fields and no other record data

  @card:MAT-001 @api @op:Matching.acceptInvite @public @negative
  Scenario: Accept invite is refused: Thanks! Someone else took this spot first. Here are other shifts that need you
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And Shift "Saturday Delivery" has 2 Confirmed Assignments and People Needed 3
    And "Ava Reed" and "Ben Ortiz" were invited to Shift "Saturday Delivery" and each got an invite link
    And "Ava Reed" already took the last spot from her invite link
    When "Ben Ortiz"'s invite key is posted to portwood/v1/matching/acceptInvite with no session
    Then the answer is HTTP 400 with label key "PW_Error_Mat_Invite_Taken"
    And "Ben Ortiz" has no Assignment on Shift "Saturday Delivery"
    And a thank-you Message is logged for "Ben Ortiz" that lists other open shifts

  @card:MAT-001 @api @op:Matching.acceptInvite @public @negative
  Scenario: Accept invite is refused: This invite has expired
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Ava Reed" was invited to Shift "Saturday Delivery" and her invite has expired
    When "Ava Reed"'s invite key is posted to portwood/v1/matching/acceptInvite with no session
    Then the answer is HTTP 400 with label key "PW_Error_Mat_Invite_Expired"
    And "Ava Reed" has no Assignment on Shift "Saturday Delivery"

  @card:MAT-001 @api @op:Matching.acceptInvite @public @negative
  Scenario: Accept invite is refused when the volunteer is no longer eligible
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Ava Reed" was invited to Shift "Saturday Delivery"
    And since then "Ava Reed" took a Confirmed Assignment on another Shift at the same time
    When "Ava Reed"'s invite key is posted to portwood/v1/matching/acceptInvite with no session
    Then the answer is HTTP 400 with label key "PW_Error_Asg_Not_Eligible"
    And "Ava Reed" has no Assignment on Shift "Saturday Delivery"

  @card:MAT-001 @api @op:Matching.acceptInvite @public @negative
  Scenario: A made-up invite key takes no spot
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    When a random 64-character key is posted to portwood/v1/matching/acceptInvite with no session
    Then the answer is HTTP 400 with label key "PW_Error_Mat_Invite_Expired"
    And no Assignment is created

  @card:MAT-001 @api @op:Matching.acceptInvite @public @negative
  Scenario: Accept invite is rate limited per email and IP
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Ava Reed" was invited to Shift "Saturday Delivery"
    And the invite links from one IP address have already been tried up to the limit in this window
    When "Ava Reed"'s invite key is posted to portwood/v1/matching/acceptInvite from that IP address
    Then the answer is HTTP 429 with label key "PW_Error_Rate_Limited"
    And no Assignment is created

  @card:MAT-001 @api @op:Matching.recommendShifts @guest
  Scenario: Shifts suggested to the signed-in volunteer from the same scoring
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And an active volunteer "Ava Reed" with Skill "Forklift" and Saturday 08:00 to 13:00 Availability
    And a Role "Greeter" in Program "Food Bank" with a Shift "Monday Greeting" next Monday from 18:00 to 20:00
    And a Shift "Past Delivery" for Role "Driver" that ended yesterday
    And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
    When "Ava Reed" posts to portwood/v1/matching/recommendShifts with:
      """json
      { "limitCount": 5, "chapters": "All" }
      """
    Then the answer is HTTP 200 with RecommendedShifts whose first shiftId is Shift "Saturday Delivery"
    And each RecommendedShift has a reasonKey and openSpots greater than 0
    And "Past Delivery" is not suggested
    And no shift "Ava Reed" is already booked on is suggested

  @card:MAT-001 @api @op:Matching.recommendShifts @guest @negative
  Scenario: Recommend shifts is refused for a bad limit
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And an active volunteer "Ava Reed"
    And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
    When "Ava Reed" posts to portwood/v1/matching/recommendShifts with limitCount 0
    Then the answer is HTTP 400 with label key "PW_Error_Validation"

  @card:MAT-001 @api @op:Matching.recommendShifts @guest
  Scenario: Recommendations never show invite-only shifts the volunteer was not invited to
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And an active volunteer "Ava Reed" with Skill "Forklift"
    And a Shift "Private Delivery" for Role "Driver" with Who Can See It "Invite Only" and no Invite for "Ava Reed"
    And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
    When "Ava Reed" posts to portwood/v1/matching/recommendShifts with limitCount 50
    Then "Private Delivery" is not in the answer

  @card:MAT-001 @api @op:Matching.recommendShifts @guest
  Scenario: Recommended shifts can keep to the chapters a volunteer follows
    Given the default Portwood Settings with Chapters On checked
    And a Chapter "North" with a Program "Food Bank" and a Chapter "South" with a Program "Tutoring"
    And open Shifts next week in Program "Food Bank" and in Program "Tutoring"
    And a volunteer "Ava Reed" who follows Chapter "North"
    And "Ava Reed" has a portal session
    When "Ava Reed" posts to portwood/v1/matching/recommendShifts with limitCount 10 and chapters "Followed"
    Then every RecommendedShift is in Program "Food Bank"
    And with chapters "All" the answer also holds shifts in Program "Tutoring"

  @card:MAT-001 @api @op:Matching.recommendShifts @guest @negative @security
  Scenario: Matching ranking refuses a missing, expired, or forged session
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And an active volunteer "Ava Reed"
    And these cases, each tried on its own:
      | session                                                                    |
      | no session                                                                 |
      | a blank session                                                            |
      | a portal session with Sign-In Type "Magic Link" that expired 1 minute ago  |
      | a portal session with Sign-In Type "Magic Link" that was revoked           |
      | a forged session key that matches no Portal Session                        |
      | a portal session with Sign-In Type "Kiosk" (no self scope)                 |
    And "Ava Reed" has the case's session
    When the portal posts to portwood/v1/matching/recommendShifts with that session and limitCount 5
    Then the answer is HTTP 401 with label key "PW_Error_Not_Authorized"
    And no query ran in the Matching service

  # ---------------------------------------------------------------------------
  # MAT-002: Skills part (PW_MatchingSkillsService)
  # ---------------------------------------------------------------------------

  @card:MAT-002 @api @op:Matching.listSkills @public
  Scenario: The skill catalog, for filters on public pages and the profile
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a Skill "Old Skill" with Active unchecked
    When a visitor with no session posts to portwood/v1/matching/listSkills
    Then the answer is HTTP 200 with SkillViews for "Forklift" and "Spanish"
    And "Old Skill" is not in the answer
    And each SkillView has only skillId, name, and category

  @card:MAT-002 @api @op:Matching.listSkills @public @bulk
  Scenario: The skill catalog with 200 skills stays in budget
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And 200 active Skills
    When a visitor with no session posts to portwood/v1/matching/listSkills
    Then the answer holds 202 SkillViews
    And the call uses at most 1 SOQL query, 0 DML statements, and 200 ms of CPU

  @card:MAT-002 @api @op:Matching.getMySkillsAndAvailability @guest
  Scenario: The signed-in volunteer's skills and weekly availability
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And an active volunteer "Ava Reed" with Volunteer Skill "Forklift" at Level "Expert"
    And "Ava Reed" has Availability on Saturday from 08:00 to 13:00
    And another volunteer "Ben Ortiz" with Volunteer Skill "Spanish"
    And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
    When "Ava Reed" posts to portwood/v1/matching/getMySkillsAndAvailability
    Then the answer is HTTP 200 with a SkillsAndAvailability holding:
      | part         | value                       |
      | skills       | Forklift                    |
      | availability | Saturday 08:00 to 13:00     |
    And nothing about "Ben Ortiz" is in the answer

  @card:MAT-002 @api @op:Matching.saveMySkillsAndAvailability @guest
  Scenario: Replace the signed-in volunteer's skills and weekly availability
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And an active volunteer "Ava Reed" with Volunteer Skill "Forklift" and Availability on Monday from 18:00 to 21:00
    And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
    When "Ava Reed" posts to portwood/v1/matching/saveMySkillsAndAvailability with:
      """json
      {
        "value": {
          "skills": [{ "skillId": "{Skill Spanish}", "level": "Expert" }],
          "availability": [{ "dayOfWeek": "Saturday", "startTime": "08:00", "endTime": "12:00" }],
          "maxDistanceKm": 25
        }
      }
      """
    Then the answer is HTTP 200 with the saved SkillsAndAvailability
    And "Ava Reed" has exactly one Volunteer Skill (PW_Volunteer_Skill__c), for Skill "Spanish"
    And "Ava Reed" has exactly one Availability (PW_Availability__c), with Day of Week "Saturday", Start Time 08:00, and End Time 12:00
    And the Monday Availability and the Forklift Volunteer Skill are gone

  @card:MAT-002 @api @op:Matching.saveMySkillsAndAvailability @guest @negative
  Scenario: Save my skills and availability is refused: The end time must be after the start time
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And an active volunteer "Ava Reed"
    And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
    When "Ava Reed" posts to portwood/v1/matching/saveMySkillsAndAvailability with one availability slot on Saturday from "12:00" to "08:00"
    Then the answer is HTTP 400 with label key "PW_Error_Mat_Bad_Time"
    And "Ava Reed"'s Volunteer Skills and Availability are unchanged

  @card:MAT-002 @api @op:Matching.saveMySkillsAndAvailability @guest @negative
  Scenario: Save my skills and availability is refused for bad answers
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And an active volunteer "Ava Reed"
    And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
    And these cases, each tried on its own:
      | bad answer                                   |
      | a startTime of "25:00"                        |
      | a dayOfWeek of "Someday"                      |
      | a skill level of "Wizard"                     |
      | effectiveTo before effectiveFrom              |
    When "Ava Reed" posts to portwood/v1/matching/saveMySkillsAndAvailability with the case's bad answer
    Then the answer is HTTP 400 with label key "PW_Error_Validation"
    And "Ava Reed"'s Volunteer Skills and Availability are unchanged

  @card:MAT-002 @api @op:Matching.saveMySkillsAndAvailability @guest @negative @security
  Scenario: Save my skills and availability refuses a skill Id that is not a Skill
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And an active volunteer "Ava Reed"
    And another volunteer "Ben Ortiz"
    And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
    When "Ava Reed" posts to portwood/v1/matching/saveMySkillsAndAvailability with a skillId that is the Id of Contact "Ben Ortiz"
    Then the answer is HTTP 400 with label key "PW_Error_Validation"
    And no Volunteer Skill is saved for "Ava Reed" or "Ben Ortiz"

  @card:MAT-002 @api @op:Matching.getMySkillsAndAvailability @op:Matching.saveMySkillsAndAvailability @guest @negative @security
  Scenario: Matching skills refuses a missing, expired, or forged session
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And an active volunteer "Ava Reed"
    And these cases, each tried on its own:
      | operation                   | session                                                                   |
      | getMySkillsAndAvailability  | no session                                                                |
      | getMySkillsAndAvailability  | a blank session                                                           |
      | getMySkillsAndAvailability  | a portal session with Sign-In Type "Magic Link" that expired 1 minute ago |
      | getMySkillsAndAvailability  | a portal session with Sign-In Type "Magic Link" that was revoked          |
      | getMySkillsAndAvailability  | a forged session key that matches no Portal Session                       |
      | saveMySkillsAndAvailability | no session                                                                |
      | saveMySkillsAndAvailability | a portal session with Sign-In Type "Magic Link" that expired 1 minute ago |
      | saveMySkillsAndAvailability | a forged session key that matches no Portal Session                       |
      | saveMySkillsAndAvailability | a portal session with Sign-In Type "Kiosk" (no self scope)                |
    And "Ava Reed" has the case's session
    When the portal posts to portwood/v1/matching/the case's operation with that session
    Then the answer is HTTP 401 with label key "PW_Error_Not_Authorized"
    And no query ran in the Matching service

  @card:MAT-002 @api @op:Matching.getSkillsAndAvailability
  Scenario: One volunteer's skills and availability (Volunteer 360 Skills and Availability tab)
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And an active volunteer "Ava Reed" with Volunteer Skill "Forklift" at Level "Expert" and Availability on Saturday from 08:00 to 13:00
    When "Casey Coordinator" calls Matching.getSkillsAndAvailability with:
      """json
      { "contactId": "{Contact Ava Reed}" }
      """
    Then the call succeeds and returns skills "Forklift" and availability "Saturday 08:00 to 13:00"

  @card:MAT-002 @api @op:Matching.getSkillsAndAvailability @negative
  Scenario: Get skills and availability is refused for a person who does not exist
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    When "Casey Coordinator" calls Matching.getSkillsAndAvailability with the Id of a deleted Contact
    Then the call is refused with "PW_Error_Not_Found"

  @card:MAT-002 @api @op:Matching.getSkillsAndAvailability @negative @security
  Scenario: Get skills and availability runs in user mode
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Una Unlisted" with no Portwood permission set
    And an active volunteer "Ava Reed" with Volunteer Skill "Forklift"
    When "Una Unlisted" calls Matching.getSkillsAndAvailability for "Ava Reed"
    Then the call returns no skills or is refused

  # ---------------------------------------------------------------------------
  # MAT-003: Find the right people for a shift (Console screen "find-people")
  # ---------------------------------------------------------------------------

  @card:MAT-003 @api @ui @op:Matching.getSkillsAndAvailability @op:Matching.inviteCandidates @op:Matching.rankCandidates
  Scenario: A coordinator invites the top five people for a shift
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And 8 active volunteers with Skill "Forklift", Saturday morning Availability, and email addresses
    And "Casey Coordinator" is signed in to the Console
    When "Casey Coordinator" opens the Console at "#/find-people" for Shift "Saturday Delivery", picks the top five people, and clicks the blue button to invite them
    Then the screen says 5 people were invited
    And a Message is logged for each of the five people with Related Record ID set to Shift "Saturday Delivery"
    And no Message is logged for the other 3 people

  @card:MAT-003 @ui @op:Matching.getSkillsAndAvailability @op:Matching.inviteCandidates @op:Matching.rankCandidates
  Scenario: Each candidate shows why they ranked where they did
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And active volunteers "Ava Reed" with Skill "Forklift" and "Ben Ortiz" with no skills, both free Saturday morning
    When "Casey Coordinator" opens the Console at "#/find-people" for Shift "Saturday Delivery"
    Then each row shows its skills, availability, distance, reliability, and recent service parts of the score in words
    And "Ava Reed" is above "Ben Ortiz" and her row says she has the Forklift skill

  @card:MAT-003 @api @ui @op:Matching.getSkillsAndAvailability @op:Matching.inviteCandidates @op:Matching.rankCandidates
  Scenario: People who cannot take the shift are not listed
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And an active volunteer "Dee Park" with a Confirmed Assignment on another Shift at the same time as "Saturday Delivery"
    And a volunteer "Ivy Inactive" with Volunteer Status "Inactive"
    And an active volunteer "Ava Reed" free on Saturday morning
    When "Casey Coordinator" opens the Console at "#/find-people" for Shift "Saturday Delivery"
    Then "Ava Reed" is listed
    And "Dee Park" and "Ivy Inactive" are not listed

  @card:MAT-003 @ui @op:Matching.inviteCandidates @op:Matching.rankCandidates @negative
  Scenario: The find people screen shows refusals in plain words
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And these cases, each tried on its own:
      | operation        | labelKey                | message                                                    |
      | rankCandidates   | PW_Error_Not_Found      | We couldn't find that. It may have been removed.           |
      | rankCandidates   | PW_Error_Validation     | Something needs a fix. Check the answers marked in red.    |
      | inviteCandidates | PW_Error_Too_Many       | That is too many at once. Pick 200 or fewer and try again. |
      | inviteCandidates | PW_Error_Asg_Shift_Full | This shift is full. You can join the waitlist instead.     |
    And Matching.the case's operation is set to fail with the case's labelKey
    When "Casey Coordinator" uses the find people screen for Shift "Saturday Delivery" until it calls the case's operation
    Then the step shows the case's message

  @card:MAT-003 @ui @op:Matching.getSkillsAndAvailability @op:Matching.inviteCandidates @op:Matching.rankCandidates @bulk @a11y
  Scenario: The candidate list stays usable with 200 people
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And rankCandidates returns 200 MatchCandidates
    When "Casey Coordinator" opens the Console at "#/find-people" for Shift "Saturday Delivery"
    Then the list is paged, sorted by score with the highest first, and every row is reachable by keyboard

  @card:MAT-003 @ui @op:Matching.getSkillsAndAvailability @op:Matching.inviteCandidates @op:Matching.rankCandidates @a11y
  Scenario: The find people screen works by keyboard only
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    When "Casey Coordinator" opens the Console at "#/find-people" for Shift "Saturday Delivery" and uses only the keyboard
    Then every control is reachable with visible focus
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------
  # MAT-004: Tell us your skills and when you are free (portal page "my-skills")
  # ---------------------------------------------------------------------------

  @card:MAT-004 @api @ui @op:Matching.acceptInvite @op:Matching.getMySkillsAndAvailability @op:Matching.listSkills @op:Matching.saveMySkillsAndAvailability @guest
  Scenario: A volunteer adds two skills and weekend mornings
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And an active volunteer "Ava Reed" with no skills and no Availability
    And "Ava Reed" is signed in to the portal by magic link
    When "Ava Reed" opens the portal at "#/my-skills", picks "Forklift" and "Spanish", picks Saturday and Sunday from 08:00 to 12:00, and clicks the blue button
    Then the page shows her two skills and two free times
    And "Ava Reed" has Volunteer Skills "Forklift" and "Spanish"
    And "Ava Reed" has Availability on Saturday and Sunday from 08:00 to 12:00

  @card:MAT-004 @api @ui @op:Matching.acceptInvite @op:Matching.getMySkillsAndAvailability @op:Matching.listSkills @op:Matching.saveMySkillsAndAvailability @guest
  Scenario: Shift picks change after saving
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And an active volunteer "Ava Reed" with no skills and Availability only on Monday from 18:00 to 21:00
    And "Ava Reed" is signed in to the portal by magic link
    When "Ava Reed" adds Skill "Forklift" and Saturday 08:00 to 13:00 on "#/my-skills", saves, and opens her suggested shifts
    Then "Saturday Delivery" is among the suggested shifts
    And it was not suggested before she saved

  @card:MAT-004 @api @ui @op:Matching.acceptInvite @op:Matching.getMySkillsAndAvailability @op:Matching.listSkills @op:Matching.saveMySkillsAndAvailability @public
  Scenario: An invite accepted signs the volunteer up
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And Shift "Saturday Delivery" has 2 Confirmed Assignments and People Needed 3
    And "Ava Reed" was invited to Shift "Saturday Delivery" and is eligible
    When "Ava Reed" opens the invite link from her email in the portal with no session
    Then the page says she is signed up for "Saturday Delivery"
    And "Ava Reed" has an Assignment on Shift "Saturday Delivery" with Status "Confirmed"
    And the page sent no session field to acceptInvite

  @card:MAT-004 @ui @op:Matching.acceptInvite @public @negative
  Scenario: The invite page shows refusals in plain words
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And these cases, each tried on its own:
      | labelKey                    | message                                                                          |
      | PW_Error_Mat_Invite_Taken   | Thanks! Someone else took this spot first. Here are other shifts that need you. |
      | PW_Error_Mat_Invite_Expired | This invite has expired.                                                         |
    And Matching.acceptInvite is set to fail with the case's labelKey
    When "Ava Reed" opens an invite link in the portal
    Then the page shows the case's message

  @card:MAT-004 @ui @op:Matching.saveMySkillsAndAvailability @guest @negative @security
  Scenario: The my skills page shows refusals in plain words
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Ava Reed" is signed in to the portal by magic link
    And these cases, each tried on its own:
      | labelKey                | message                                                            |
      | PW_Error_Not_Authorized | You can't do that. Sign in again, or ask a coordinator for access. |
      | PW_Error_Validation     | Something needs a fix. Check the answers marked in red.            |
      | PW_Error_Mat_Bad_Time   | The end time must be after the start time.                         |
    And Matching.saveMySkillsAndAvailability is set to fail with the case's labelKey
    When "Ava Reed" saves her skills on "#/my-skills"
    Then the step shows the case's message

  @card:MAT-004 @ui @op:Matching.acceptInvite @op:Matching.getMySkillsAndAvailability @op:Matching.listSkills @op:Matching.saveMySkillsAndAvailability @guest
  Scenario: The my skills page sends a signed-out person to Sign in
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And nobody is signed in to the portal
    When the visitor opens the portal at "#/my-skills"
    Then the page shows Sign in
    And no signed-in operation was called

  @card:MAT-004 @ui @op:Matching.acceptInvite @op:Matching.getMySkillsAndAvailability @op:Matching.listSkills @op:Matching.saveMySkillsAndAvailability @guest @security
  Scenario: A 401 answer on the my skills page clears the session
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Ava Reed" is signed in to the portal by magic link
    And her Portal Session is revoked
    When "Ava Reed" opens the portal at "#/my-skills"
    Then the stored session is cleared and the page shows Sign in
    And the session key appeared only in POST bodies, never in a URL or a log line

  @card:MAT-004 @ui @op:Matching.acceptInvite @op:Matching.getMySkillsAndAvailability @op:Matching.listSkills @op:Matching.saveMySkillsAndAvailability @guest @a11y
  Scenario: The my skills page works on a small screen and by keyboard
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Ava Reed" is signed in to the portal by magic link
    When "Ava Reed" opens "#/my-skills" at 320 px wide with the browser zoomed to 200% and uses only the keyboard
    Then every control is reachable with visible focus and nothing is cut off
    And axe finds no WCAG 2.1 AA violations

  @card:MAT-004 @ui @op:Matching.acceptInvite @op:Matching.getMySkillsAndAvailability @op:Matching.listSkills @op:Matching.saveMySkillsAndAvailability @guest @bulk @a11y
  Scenario: The skill list stays usable with 200 skills
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And listSkills returns 200 SkillViews
    And "Ava Reed" is signed in to the portal by magic link
    When "Ava Reed" opens the portal at "#/my-skills"
    Then the skill list is paged or searchable, sorted by name, and every skill is reachable by keyboard

  # ---------------------------------------------------------------------------
  # MAT-005: See skills and free times on a record (LWC pwSkillsAvailability)
  # ---------------------------------------------------------------------------

  @card:MAT-005 @api @ui @op:Matching.getSkillsAndAvailability
  Scenario: Skills show with their level
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And an active volunteer "Ava Reed" with Volunteer Skill "Forklift" at Level "Expert" and "Spanish" at Level "Beginner"
    And "Casey Coordinator" is signed in to Salesforce
    When "Casey Coordinator" opens Contact "Ava Reed" from the Contacts list view
    Then the skills card shows "Forklift" with "Expert" and "Spanish" with "Beginner"

  @card:MAT-005 @ui @op:Matching.getSkillsAndAvailability
  Scenario: Free times show as a week grid
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And an active volunteer "Ava Reed" with Availability on Saturday from 08:00 to 13:00 and on Monday from 18:00 to 21:00
    When "Casey Coordinator" opens Contact "Ava Reed"
    Then the card shows a Monday to Sunday grid with Saturday morning and Monday evening marked free, in words as well as color

  @card:MAT-005 @ui @op:Matching.getSkillsAndAvailability
  Scenario: A person with none says so
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And an active volunteer "Cy Lane" with no Volunteer Skills and no Availability
    When "Casey Coordinator" opens Contact "Cy Lane"
    Then the card says no skills or free times are saved yet

  @card:MAT-005 @ui @op:Matching.getSkillsAndAvailability @negative
  Scenario: The skills card shows "not found" in plain words
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And Matching.getSkillsAndAvailability is set to fail with "PW_Error_Not_Found"
    When "Casey Coordinator" opens Contact "Ava Reed"
    Then the card shows "We couldn't find that. It may have been removed."

  @card:MAT-005 @ui @op:Matching.getSkillsAndAvailability @a11y
  Scenario: The skills card links to the Console and passes accessibility checks
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Skill "Forklift" with Category "Skill"
    And a Skill "Spanish" with Category "Language"
    And a Role "Driver" in Program "Food Bank" that needs Skill "Forklift" with Importance "Important"
    And a Location "North Warehouse" with Time Zone "America/Chicago" and a Map Point
    And a Shift "Saturday Delivery" for Role "Driver" at Location "North Warehouse" next Saturday from 09:00 to 12:00 with People Needed 3
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    When "Casey Coordinator" opens Contact "Ava Reed"
    Then the "Open in Console" link points at the Console route for "Ava Reed"'s skills and availability
    And the card is usable by keyboard only and the sa11y check finds no violations

  # ---------------------------------------------------------------------------------------------
  # MAT-007 Save how far a volunteer will travel
  # ---------------------------------------------------------------------------------------------

  @card:MAT-007 @api @op:Matching.saveMySkillsAndAvailability @guest
  Scenario: A volunteer saves how far they will travel
    Given "Ava Reed" has a portal session
    When Ava saves her skills and availability with maxDistanceKm 25
      """
      Contact (PW_Max_Distance_Km__c)
      """
    Then Ava's Contact has Max Travel Distance (km) 25
    And getMySkillsAndAvailability answers maxDistanceKm 25
    And saving maxDistanceKm 0 is refused with "PW_Error_Validation"

  @card:MAT-008 @api @op:Matching.scoreForShifts @system @bulk
  Scenario: Score 50 shifts for 400 volunteers with a fixed number of queries
    Given 50 open Shifts in the next week across 5 Roles with Skills
    And 400 Active volunteers with Skills, weekly Availability, and past Assignments
    When the system calls Matching.scoreForShifts with the 50 shiftIds and the 400 contactIds
    Then the answer has one ShiftScores per shift, in the order given, each with 400 candidates best first
    And the call uses at most 5 SOQL queries, 0 DML statements, and 10000 ms of CPU
    And a call with 1 shift uses the same number of queries

  @card:MAT-008 @api @op:Matching.scoreForShifts @op:Matching.scoreForShift @system
  Scenario: Scores for many shifts match scoring each shift alone
    Given a Shift "Monday Sort" needing the Important Skill "Forklift"
    And "Ava Reed" has "Forklift", a weekly window covering the shift, lives 4 km away, and last served 20 days ago
    And "Ben Ortiz" has no history, no matching Skill, and lives 50 km away
    When the system scores both for "Monday Sort" with scoreForShifts and with scoreForShift
    Then both answers are the same
    And "Ava Reed" has skillScore 40, availabilityScore 20, distanceScore 15, and recencyScore 10
    And "Ben Ortiz" has skillScore 0, distanceScore 0, and reliabilityScore 8
