@module:wtl
Feature: Waitlist
  Keeps the line for full shifts. When a spot opens, the first person in line who can still take
  the shift gets it and an email; anyone who can no longer take it is skipped and told why. Staff
  can see the line, put it in a new order, and move people onto the shift by hand.

  # ---------------------------------------------------------------------------------------------
  # WTL-001 Waitlist service
  # ---------------------------------------------------------------------------------------------

  @card:WTL-001 @api @op:Waitlist.listWaitlist
  Scenario: List the line for a shift in order
    Given a coordinator
    And a Shift "Saturday Food Sort" with 2 People Needed and 2 Confirmed Assignments
    And these people are waiting for the shift:
      | Person    | Status     | Waitlist Position | Requested         |
      | Ana Ruiz  | Waitlisted | 1                 | 3 days ago        |
      | Ben Cole  | Waitlisted | 2                 | 2 days ago        |
      | Cara Diaz | Waitlisted | 3                 | yesterday         |
    And the waitlist rows are these Assignment fields
      """
      Shift = PW_Shift__c (PW_Capacity__c = 2)
      Assignment = PW_Assignment__c (PW_Shift__c, PW_Contact__c, PW_Status__c = Waitlisted, PW_Waitlist_Position__c, CreatedDate = Requested)
      """
    And Eligibility.checkEligibility answers that Ana and Cara may take the shift and Ben may not
    When the coordinator lists the waitlist for "Saturday Food Sort"
    Then the answer has 3 WaitlistEntries in this order: Ana at position 1, Ben at position 2, Cara at position 3
    And each entry carries the person's Assignment Id, Contact Id, name, and the time they asked
    And Ana's and Cara's entries have stillEligible true and Ben's has stillEligible false

  @card:WTL-001 @api @op:Waitlist.listWaitlist @negative
  Scenario: The waitlist for a shift that was deleted is refused
    Given a coordinator
    And a Shift "Old Shift" that was deleted
    When the coordinator lists the waitlist for "Old Shift"
    Then the call is refused with "PW_Error_Not_Found"

  @card:WTL-001 @api @op:Waitlist.listWaitlist @negative @security
  Scenario: The waitlist shows nothing to a user without a Portwood permission set
    Given a user with no Portwood permission set
      """
      None of PW_Admin, PW_Coordinator, PW_Shift_Lead, PW_Chapter_Coordinator
      """
    And a full Shift "Saturday Food Sort" with Ana Ruiz waitlisted at position 1
    When that user lists the waitlist for "Saturday Food Sort"
    Then the call is refused with "PW_Error_Not_Found"
    And no waitlist entry is in the answer
    And Ana's Assignment is unchanged

  @card:WTL-001 @api @op:Waitlist.promoteNext @system
  Scenario: Fill open spots on these shifts from their waitlists, skipping anyone no longer eligible
    Given a Shift "Saturday Food Sort" with 3 People Needed and 2 Confirmed Assignments, so 1 spot is open
    And Ana Ruiz waitlisted at position 1, Ben Cole at position 2, and Cara Diaz at position 3
    And Eligibility.checkEligibility answers that Ana may not take the shift because her waiver expired, and Ben and Cara may
      """
      Ana's EligibilityResult: eligible = false, reasons = [ { code: ExpiredWaiver, blocking: true } ]
      """
    When the system promotes the next people on "Saturday Food Sort"
    Then Ben's Assignment has Status "Confirmed", Source unchanged, and no Waitlist Position
    And Ana's Assignment is still "Waitlisted" and was not given the spot
    And Cara's Assignment is still "Waitlisted" at position 2, and Ana is at position 1
    And the answer has one PromotionResult for the shift with Ben's Assignment promoted, Ana's Assignment skipped, and openSpotsLeft 0
    And a "Waitlist spot confirmed" email (PW_Waitlist_Promoted) is queued for Ben
    And a "Waitlist skipped" email (PW_Waitlist_Skipped) is queued for Ana, saying her waiver expired
    And a PW_Assignment_Changed__e event is published for Ben's Assignment with Change "Promoted", Old Status "Waitlisted", and New Status "Confirmed"
      """
      PW_Assignment_Changed__e (PW_Record_Id__c = Ben's Assignment, PW_Shift_Id__c, PW_Contact_Id__c = Ben, PW_Change_Type__c = Promoted, PW_Old_Status__c = Waitlisted, PW_New_Status__c = Confirmed)
      """

  @card:WTL-001 @api @op:Waitlist.promoteNext @system
  Scenario: Promotion never fills a shift past its People Needed
    Given a Shift "Saturday Food Sort" with 2 People Needed and 2 Confirmed Assignments
    And Ana Ruiz and Ben Cole waitlisted at positions 1 and 2, both eligible
    When the system promotes the next people on "Saturday Food Sort"
    Then Ana's and Ben's Assignments are still "Waitlisted"
    And the shift still has 2 Confirmed Assignments and 0 Open Spots
    And the answer has a PromotionResult with no promoted Assignments and openSpotsLeft 0
    And no email is queued
    And no PW_Assignment_Changed__e event is published

  @card:WTL-001 @api @op:Waitlist.promoteNext @system
  Scenario: Two open spots go to the first two eligible people in line
    Given a Shift "Saturday Food Sort" with 4 People Needed and 2 Confirmed Assignments
    And Ana Ruiz, Ben Cole, and Cara Diaz waitlisted at positions 1, 2, and 3, all eligible
    When the system promotes the next people on "Saturday Food Sort"
    Then Ana's and Ben's Assignments have Status "Confirmed"
    And Cara's Assignment is still "Waitlisted" at position 1
    And the answer has openSpotsLeft 0

  @card:WTL-001 @api @op:Waitlist.promoteNext @system @negative
  Scenario: Promote next is refused for more than 50 shifts
    Given 51 Shifts, each with one open spot and one waitlisted person
    When the system promotes the next people on all 51 shifts in one call
    Then the call is refused with "PW_Error_Too_Many"
    And no Assignment changes

  @card:WTL-001 @api @op:Waitlist.promoteNext @system @bulk
  Scenario: Promote the next person on 50 shifts in one call
    Given 50 Shifts, each with 1 open spot and 2 eligible waitlisted people
    When the system promotes the next people on all 50 shifts in one call
    Then on each shift the person at position 1 has Status "Confirmed" and the other is at position 1 of the waitlist
    And 50 "Waitlist spot confirmed" email (PW_Waitlist_Promoted)s are queued
    And 50 PW_Assignment_Changed__e events are published
    And Eligibility.checkEligibility is called once
    And the call stays within 14 SOQL queries, 3 DML statements, and 5000 ms of CPU

  @card:WTL-001 @api @op:Waitlist.promoteManually
  Scenario: Staff move chosen people off the waitlist onto the shift, even past the line order
    Given a coordinator
    And a Shift "Saturday Food Sort" with 3 People Needed and 2 Confirmed Assignments
    And Ana Ruiz waitlisted at position 1 and Ben Cole at position 2
    When the coordinator promotes Ben's Assignment by hand
    Then Ben's Assignment has Status "Confirmed" and no Waitlist Position
    And Ana's Assignment is still "Waitlisted" at position 1
    And the answer has a PromotionResult with Ben's Assignment promoted and openSpotsLeft 0
    And a "Waitlist spot confirmed" email (PW_Waitlist_Promoted) is queued for Ben
    And a PW_Assignment_Changed__e event is published for Ben's Assignment with New Status "Confirmed"

  @card:WTL-001 @api @op:Waitlist.promoteManually @negative
  Scenario: Promote manually is refused: That person is not on the waitlist for this shift
    Given a coordinator
    And a Shift "Saturday Food Sort" with 3 People Needed
    And Dev Shah with a "Confirmed" Assignment on the shift
    When the coordinator promotes Dev's Assignment by hand
    Then the call is refused with "PW_Error_Wtl_Not_Waitlisted"
    And Dev's Assignment is unchanged
    And no email is queued

  @card:WTL-001 @api @op:Waitlist.promoteManually @negative
  Scenario: Promote manually is refused when the shift is already full
    Given a coordinator
    And a Shift "Saturday Food Sort" with 2 People Needed and 2 Confirmed Assignments
    And Ana Ruiz waitlisted at position 1
    When the coordinator promotes Ana's Assignment by hand
    Then the call is refused with "PW_Error_Asg_Shift_Full"
    And Ana's Assignment is still "Waitlisted" at position 1
    And the shift still has 2 Confirmed Assignments

  @card:WTL-001 @api @op:Waitlist.promoteManually @negative
  Scenario: Promote manually is refused with no Assignments
    Given a coordinator
    When the coordinator promotes an empty list of Assignments by hand
    Then the call is refused with "PW_Error_Validation"

  @card:WTL-001 @api @op:Waitlist.promoteManually @bulk
  Scenario: Promote 200 people by hand in one call
    Given a coordinator
    And 200 Shifts, each with 1 open spot and 1 waitlisted person
    When the coordinator promotes all 200 waitlisted Assignments by hand in one call
    Then all 200 Assignments have Status "Confirmed"
    And 200 "Waitlist spot confirmed" email (PW_Waitlist_Promoted)s are queued
    And the call stays within 12 SOQL queries, 3 DML statements, and 3000 ms of CPU

  @card:WTL-001 @api @op:Waitlist.reorderWaitlist
  Scenario: Staff put the line for one shift in a new order
    Given a coordinator
    And a full Shift "Saturday Food Sort" with Ana Ruiz at position 1, Ben Cole at position 2, and Cara Diaz at position 3
    When the coordinator reorders the waitlist for "Saturday Food Sort" as Cara, Ana, Ben
      """
      { "shiftId": "{Saturday Food Sort}", "orderedAssignmentIds": ["{Cara's Assignment}", "{Ana's Assignment}", "{Ben's Assignment}"] }
      """
    Then Cara's Waitlist Position is 1, Ana's is 2, and Ben's is 3
    And the answer has 3 WaitlistEntries in that order
    And every Assignment is still "Waitlisted"
    And no email is queued

  @card:WTL-001 @api @op:Waitlist.reorderWaitlist @negative
  Scenario: Reorder waitlist is refused: The waitlist changed while you were sorting it. Reload and try again
    Given a coordinator
    And a full Shift "Saturday Food Sort" with Ana Ruiz, Ben Cole, and Cara Diaz waitlisted at positions 1, 2, and 3
    And Dev Shah joined the waitlist at position 4 after the coordinator loaded it
    When the coordinator reorders the waitlist as Cara, Ana, Ben, leaving out Dev
    Then the call is refused with "PW_Error_Wtl_Order_Mismatch"
    And Ana is still at position 1, Ben at 2, Cara at 3, and Dev at 4

  @card:WTL-001 @api @op:Waitlist.reorderWaitlist @negative
  Scenario: Reorder waitlist is refused when a person from another shift is in the list
    Given a coordinator
    And a full Shift "Saturday Food Sort" with Ana Ruiz and Ben Cole waitlisted at positions 1 and 2
    And a full Shift "Sunday Food Sort" with Cara Diaz waitlisted at position 1
    When the coordinator reorders the "Saturday Food Sort" waitlist as Cara, Ben, Ana
    Then the call is refused with "PW_Error_Wtl_Order_Mismatch"
    And no Waitlist Position changes on either shift

  @card:WTL-001 @api @op:Waitlist.reorderWaitlist @negative
  Scenario: Reorder waitlist is refused when one person is listed twice
    Given a coordinator
    And a full Shift "Saturday Food Sort" with Ana Ruiz and Ben Cole waitlisted at positions 1 and 2
    When the coordinator reorders the waitlist as Ben, Ben, Ana
    Then the call is refused with "PW_Error_Validation"
    And no Waitlist Position changes

  @card:WTL-001 @api @op:Waitlist.reorderWaitlist @bulk
  Scenario: Reorder a waitlist of 200 people in one call
    Given a coordinator
    And a full Shift "Big Day" with 200 people waitlisted at positions 1 to 200
    When the coordinator reorders the waitlist in reverse order
    Then the person who was at position 200 is at position 1 and the person who was at position 1 is at position 200
    And the call stays within 2 SOQL queries, 1 DML statement, and 800 ms of CPU

  @card:WTL-001 @api @op:Waitlist.getMyWaitlistPlace @guest
  Scenario: Tell the signed-in person their place in line for a shift
    Given a full Shift "Saturday Food Sort" with Ben Cole at position 1, Cara Diaz at position 2, and Ana Ruiz at position 3
    And Ana is signed in to the portal
    When Ana asks for her place in line for "Saturday Food Sort"
      """
      POST /services/apexrest/portwood/v1/waitlist/getMyWaitlistPlace  { "session": "<Ana's session key>", "shiftId": "{Saturday Food Sort}" }
      """
    Then the answer is a MyWaitlistPlace with Ana's Assignment Id, the shift Id, position 3, and aheadOfYou 2
    And the answer has no names of the people ahead of her

  @card:WTL-001 @api @op:Waitlist.getMyWaitlistPlace @guest @negative @security
  Scenario: A volunteer cannot learn someone else's place in line
    Given a full Shift "Saturday Food Sort" with Ben Cole waitlisted at position 1
    And Ana Ruiz has no Assignment on the shift
    And Ana is signed in to the portal
    When Ana asks for her place in line for "Saturday Food Sort"
    Then the call is refused with "PW_Error_Wtl_Not_Waitlisted" with status 400
    And the answer holds nothing about Ben's Assignment or position

  @card:WTL-001 @api @op:Waitlist.getMyWaitlistPlace @guest @negative @security
  Scenario: A volunteer cannot name another person's Assignment to read a place in line
    Given a full Shift "Saturday Food Sort" with Ben Cole waitlisted at position 1
    And Ana is signed in to the portal
    When Ana asks for her place in line with Ben's Contact Id added to the request body
      """
      { "session": "<Ana's session key>", "shiftId": "{Saturday Food Sort}", "contactId": "{Ben Cole}" }
      """
    Then the call is refused with status 400, because the body has a field the operation does not take
    And the answer holds nothing about Ben's position

  @card:WTL-001 @api @op:Waitlist.getMyWaitlistPlace @guest @negative @security
  Scenario: Waitlist core refuses a missing, expired, or forged session
    Given a full Shift "Saturday Food Sort" with Ana Ruiz waitlisted at position 1
    When each of these sessions asks for Ana's place in line for "Saturday Food Sort":
      | session                                                    |
      | no session                                                 |
      | a blank session                                            |
      | an expired session for Ana                                 |
      | a revoked session for Ana                                  |
      | a forged session                                           |
      | a session for Ana without the self scope (a kiosk session) |
    Then every call is refused with "PW_Error_Not_Authorized" with status 401
    And no query runs after the session check

  # ---------------------------------------------------------------------------------------------
  # WTL-002 Work the waitlist (Console screen)
  # ---------------------------------------------------------------------------------------------

  @card:WTL-002 @api @ui @op:Waitlist.listWaitlist @op:Waitlist.promoteManually
  Scenario: A coordinator promotes the second person on the waitlist
    Given a coordinator has the Console open on the waitlist for a full Shift "Saturday Food Sort"
      """
      {{org}}/lightning/n/PW_Console#/shifts/waitlist
      """
    And the shift has 3 People Needed and 2 Confirmed Assignments
    And Ana Ruiz is waitlisted at position 1 and Ben Cole at position 2
    When the coordinator clicks Promote on Ben's row
    Then Ben's row leaves the waitlist and the screen says Ben has the spot
    And Ana is still first in line
    And Ben's Assignment has Status "Confirmed"

  @card:WTL-002 @api @ui @op:Waitlist.listWaitlist @op:Waitlist.reorderWaitlist
  Scenario: A coordinator moves a person to the top
    Given a coordinator has the Console open on the waitlist for a full Shift "Saturday Food Sort"
    And Ana Ruiz, Ben Cole, and Cara Diaz are waitlisted at positions 1, 2, and 3
    When the coordinator moves Cara to the top with the arrow buttons
    Then the list reads Cara, Ana, Ben
    And Cara's Waitlist Position is 1, Ana's is 2, and Ben's is 3
    And after a reload the list still reads Cara, Ana, Ben

  @card:WTL-002 @api @ui @op:Waitlist.promoteManually
  Scenario: A promoted person gets a confirmation
    Given a coordinator has the Console open on the waitlist for a Shift "Saturday Food Sort" with 1 open spot
    And Ana Ruiz is waitlisted at position 1 and allows email
    When the coordinator clicks Promote on Ana's row
    Then a "Waitlist spot confirmed" email (PW_Waitlist_Promoted) is queued for Ana, related to her Assignment
    And a PW_Assignment_Changed__e event is published for Ana's Assignment with New Status "Confirmed"

  @card:WTL-002 @api @ui @op:Waitlist.promoteManually @negative
  Scenario: Promoting on a full shift says what to do
    Given a coordinator has the Console open on the waitlist for a full Shift "Saturday Food Sort"
    And the shift has 2 People Needed and 2 Confirmed Assignments
    And Ana Ruiz is waitlisted at position 1
    When the coordinator clicks Promote on Ana's row
    Then the screen shows the message for "PW_Error_Asg_Shift_Full"
    And Ana is still first in line

  @card:WTL-002 @api @ui @op:Waitlist.reorderWaitlist @negative
  Scenario: A waitlist that changed while sorting asks for a reload
    Given a coordinator has the Console open on the waitlist for a full Shift "Saturday Food Sort"
    And Ana Ruiz and Ben Cole are waitlisted at positions 1 and 2
    And Cara Diaz joins the waitlist after the screen loaded
    When the coordinator moves Ben to the top
    Then the screen shows the message for "PW_Error_Wtl_Order_Mismatch" with a Reload button
    And no Waitlist Position changes

  @card:WTL-002 @api @ui @op:Waitlist.promoteManually @negative
  Scenario: Promoting someone who already left the waitlist says so
    Given a coordinator has the Console open on the waitlist for a full Shift "Saturday Food Sort"
    And Ana Ruiz is waitlisted at position 1
    And Ana cancels her Assignment after the screen loaded
    When the coordinator clicks Promote on Ana's row
    Then the screen shows the message for "PW_Error_Wtl_Not_Waitlisted"
    And Ana's Assignment stays "Cancelled"

  @card:WTL-002 @api @ui @op:Waitlist.listWaitlist @negative
  Scenario: The waitlist screen for a deleted shift says it is gone
    Given a coordinator opens the Console waitlist for a Shift that was deleted
    When the screen loads
    Then the screen shows the message for "PW_Error_Not_Found"

  @card:WTL-002 @ui @op:Waitlist.listWaitlist @bulk
  Scenario: A waitlist of 200 people stays usable on the screen
    Given a coordinator has the Console open on the waitlist for a full Shift "Big Day"
    And 200 people are waitlisted on it
    When the screen loads
    Then the list shows the people a page at a time, in line order
    And the coordinator can reach every page and every row with the keyboard alone

  @card:WTL-002 @ui @a11y
  Scenario: The waitlist screen works with the keyboard alone
    Given a coordinator has the Console open on the waitlist for a full Shift "Saturday Food Sort" with 3 people waiting
    When the coordinator moves a person up and promotes a person using only the keyboard
    Then every control is reachable with Tab and shows a visible focus ring
    And moving a person up is possible without dragging
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------------------------
  # WTL-003 Work the waitlist from a shift record (LWC)
  # ---------------------------------------------------------------------------------------------

  @card:WTL-003 @api @ui @op:Waitlist.listWaitlist
  Scenario: The waitlist shows in order
    Given a coordinator
    And a full Shift "Saturday Food Sort" with Ana Ruiz, Ben Cole, and Cara Diaz waitlisted at positions 1, 2, and 3
    When the coordinator opens the "Saturday Food Sort" Shift record
      """
      {{org}}/lightning/o/PW_Shift__c/list, then the record; component pwWaitlistCard
      """
    Then the Waitlist card lists Ana, Ben, and Cara in that order, each with their position

  @card:WTL-003 @api @ui @op:Waitlist.promoteManually
  Scenario: Promote fills the spot
    Given a coordinator
    And a Shift "Saturday Food Sort" with 3 People Needed, 2 Confirmed Assignments, and Ana Ruiz waitlisted at position 1
    And the coordinator has the Shift record open
    When the coordinator clicks Promote next to Ana on the Waitlist card
    Then Ana leaves the Waitlist card
    And the shift shows 0 Open Spots
    And Ana's Assignment has Status "Confirmed"

  @card:WTL-003 @api @ui @op:Waitlist.listWaitlist
  Scenario: An empty waitlist says so
    Given a coordinator
    And a Shift "Saturday Food Sort" with nobody waitlisted
    When the coordinator opens the "Saturday Food Sort" Shift record
    Then the Waitlist card says nobody is waiting
    And it shows no Promote button

  @card:WTL-003 @api @ui @op:Waitlist.promoteManually @negative
  Scenario: Promote on a full shift shows the reason on the card
    Given a coordinator
    And a Shift "Saturday Food Sort" with 2 People Needed, 2 Confirmed Assignments, and Ana Ruiz waitlisted at position 1
    And the coordinator has the Shift record open
    When the coordinator clicks Promote next to Ana on the Waitlist card
    Then the card shows the message for "PW_Error_Asg_Shift_Full"
    And Ana is still first on the card

  @card:WTL-003 @ui @op:Waitlist.listWaitlist @bulk
  Scenario: A waitlist of 200 people pages on the shift record
    Given a coordinator
    And a full Shift "Big Day" with 200 people waitlisted
    When the coordinator opens the "Big Day" Shift record
    Then the Waitlist card shows the people a page at a time, in line order, and can page to the last person

  @card:WTL-003 @ui @a11y
  Scenario: The Waitlist card works with the keyboard alone
    Given a coordinator has a full Shift record open with 3 people on the Waitlist card
    When the coordinator promotes a person using only the keyboard
    Then every control on the card is reachable with Tab and shows a visible focus ring
    And the sa11y accessibility check finds no violations
