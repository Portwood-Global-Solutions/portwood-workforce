@module:swp
Feature: Swaps
  Lets people trade shifts and fill gaps on their own: a volunteer offers a shift they cannot make,
  another eligible volunteer claims it, and a coordinator approves it (or it is approved on its own
  when the org says so). Coverage requests and the nightly auto-fill email the best-fit people in
  waves until the shift is full.

  # ---------------------------------------------------------------------------------------------
  # SWP-001 Swaps service: swaps
  # ---------------------------------------------------------------------------------------------

  @card:SWP-001 @api @op:Swaps.offerMyShift @guest
  Scenario: The signed-in volunteer offers one of their shifts to others
    Given a shift "Saturday Food Sort" that starts in 5 days with 6 People Needed
      """
      Shift = PW_Shift__c (PW_Start__c = now + 5 days, PW_Capacity__c = 6, PW_Status__c = Open)
      """
    And a volunteer "Ana Ruiz" with a Confirmed Assignment on "Saturday Food Sort"
      """
      Assignment = PW_Assignment__c (PW_Shift__c, PW_Contact__c, PW_Status__c = Confirmed)
      """
    And Ana is signed in to the portal
    When Ana offers her "Saturday Food Sort" Assignment with the note "Family trip"
      """
      POST /services/apexrest/portwood/v1/swaps/offerMyShift  { "session": "<Ana's session key>", "assignmentId": "{Ana's Assignment}", "note": "Family trip" }
      """
    Then a Shift Swap exists with Status "Offered", Offered Assignment Ana's Assignment, Offered On now, and Note "Family trip"
      """
      Shift Swap = PW_Shift_Swap__c (PW_Offered_Booking__c, PW_Status__c, PW_Offered_On__c, PW_Note__c, PW_Claimant__c blank)
      """
    And the answer is a SwapOffer with status "Offered", shiftName "Saturday Food Sort", the shift's start, and no claimedByName
    And Ana's Assignment is still "Confirmed", because she keeps the shift until a swap is approved

  @card:SWP-001 @api @op:Swaps.offerMyShift @guest @negative @security
  Scenario: Offer my shift is refused: You can only offer your own shifts
    Given a shift "Saturday Food Sort" that starts in 5 days
    And volunteers "Ana Ruiz" and "Ben Cole", each with a Confirmed Assignment on "Saturday Food Sort"
    And Ana is signed in to the portal
    When Ana offers Ben's Assignment
    Then the call is refused with "PW_Error_Swp_Not_Yours" with status 400
    And no Shift Swap is created
    And Ben's Assignment is unchanged

  @card:SWP-001 @api @op:Swaps.offerMyShift @guest @negative
  Scenario: Offer my shift is refused: This shift starts too soon to swap
    Given Portwood Settings has Swap Cutoff (Hours Before) 12
      """
      PW_Settings__mdt.Default.PW_Swap_Cutoff_Hours__c = 12
      """
    And a shift "Morning Delivery" that starts in 1 hour
    And a volunteer "Ana Ruiz" with a Confirmed Assignment on "Morning Delivery"
    And Ana is signed in to the portal
    When Ana offers her "Morning Delivery" Assignment
    Then the call is refused with "PW_Error_Swp_Too_Late" with status 400
    And no Shift Swap is created

  @card:SWP-001 @api @op:Swaps.listSwapOffers @guest
  Scenario: Offered shifts the signed-in volunteer is eligible to claim
    Given these shifts, each starting in 4 days at a different time:
      | Shift Name         | Offered by | Swap Status |
      | Saturday Food Sort | Ben Cole   | Offered     |
      | Warehouse Lift     | Cara Diaz  | Offered     |
      | Pantry Greeter     | Dev Shah   | Claimed     |
    And a volunteer "Ana Ruiz" who is not on any of these shifts
    And Eligibility.checkEligibility answers that Ana may take "Saturday Food Sort" but not "Warehouse Lift" (MissingTraining)
    And Ana is signed in to the portal
    When Ana lists the swap offers
    Then the answer has 1 SwapOffer: "Saturday Food Sort" offered by Ben, with status "Offered"
    And "Warehouse Lift" is not listed, because Ana is not eligible
    And "Pantry Greeter" is not listed, because it is already claimed

  @card:SWP-001 @api @op:Swaps.listSwapOffers @guest
  Scenario: A volunteer never sees her own offers in the swap list
    Given a volunteer "Ana Ruiz" who offered her "Saturday Food Sort" Assignment
    And Ana is signed in to the portal
    When Ana lists the swap offers
    Then her own "Saturday Food Sort" offer is not in the answer

  @card:SWP-001 @api @op:Swaps.claimSwap @guest
  Scenario: The signed-in volunteer claims an offered shift; it waits for approval unless the org auto-approves
    Given Portwood Settings has Approve Swaps Automatically false
      """
      PW_Settings__mdt.Default.PW_Auto_Approve_Swaps__c = false
      """
    And a volunteer "Ben Cole" who offered his "Saturday Food Sort" Assignment, starting in 5 days
    And a volunteer "Ana Ruiz" whom Eligibility.checkEligibility finds eligible for "Saturday Food Sort"
    And Ana is signed in to the portal
    When Ana claims Ben's offer
    Then the Shift Swap has Status "Claimed", Claimed By Ana, and Claimed On now
      """
      PW_Shift_Swap__c (PW_Status__c = Claimed, PW_Claimant__c = Ana, PW_Claimed_On__c = now)
      """
    And the answer is a SwapOffer with status "Claimed" and claimedByName naming Ana
    And Ben's Assignment is still "Confirmed" and Ana has no Assignment on the shift yet
    And a "Swap claimed" email (PW_Swap_Claimed) is queued for Ben
    And no PW_Assignment_Changed__e event is published

  @card:SWP-001 @api @op:Swaps.claimSwap @guest
  Scenario: A claim is approved at once when the org auto-approves swaps
    Given Portwood Settings has Approve Swaps Automatically true
    And a volunteer "Ben Cole" who offered his "Saturday Food Sort" Assignment, starting in 5 days
    And a volunteer "Ana Ruiz" whom Eligibility.checkEligibility finds eligible for "Saturday Food Sort"
    And Ana is signed in to the portal
    When Ana claims Ben's offer
    Then the Shift Swap has Status "Approved" and Claimed By Ana
    And Ben's Assignment has Status "Cancelled"
    And Ana has a Confirmed Assignment on "Saturday Food Sort" with Source "Swap"
      """
      PW_Assignment__c (PW_Contact__c = Ana, PW_Status__c = Confirmed, PW_Source__c = Swap)
      """
    And the shift's Filled count is the same as before the swap
    And a PW_Assignment_Changed__e event is published for Ben's Assignment with New Status "Cancelled" and one for Ana's with New Status "Confirmed"
    And a "Swap approved" email (PW_Swap_Approved) is queued for Ana and for Ben

  @card:SWP-001 @api @op:Swaps.claimSwap @guest @negative
  Scenario: Claim swap is refused when someone already claimed the shift
    Given a volunteer "Ben Cole" who offered his "Saturday Food Sort" Assignment
    And a volunteer "Cara Diaz" who already claimed it
    And a volunteer "Ana Ruiz" who is eligible for the shift
    And Ana is signed in to the portal
    When Ana claims Ben's offer
    Then the call is refused with "PW_Error_Swp_Already_Claimed" with status 400
    And the Shift Swap still has Claimed By Cara

  @card:SWP-001 @api @op:Swaps.claimSwap @guest @negative
  Scenario: Claim swap is refused for the volunteer's own offer
    Given a volunteer "Ana Ruiz" who offered her "Saturday Food Sort" Assignment
    And Ana is signed in to the portal
    When Ana claims her own offer
    Then the call is refused with "PW_Error_Swp_Own_Offer" with status 400
    And the Shift Swap still has Status "Offered"

  @card:SWP-001 @api @op:Swaps.claimSwap @guest @negative
  Scenario: Claim swap is refused when the volunteer is not eligible
    Given a volunteer "Ben Cole" who offered his "Warehouse Lift" Assignment
    And a volunteer "Ana Ruiz" whom Eligibility.checkEligibility blocks from "Warehouse Lift" because she has not passed "Safe Lifting" training
    And Ana is signed in to the portal
    When Ana claims Ben's offer
    Then the call is refused with "PW_Error_Asg_Not_Eligible" with status 400
    And the Shift Swap still has Status "Offered" and no Claimed By
    And Ana has no Assignment on "Warehouse Lift"

  @card:SWP-001 @api @op:Swaps.claimSwap @guest @negative
  Scenario: Claim swap is refused when the volunteer already has a shift at that time
    Given a volunteer "Ben Cole" who offered his "Saturday Food Sort" Assignment, Saturday 9:00 to 12:00
    And a volunteer "Ana Ruiz" with a Confirmed Assignment on "Pantry Greeter", Saturday 10:00 to 13:00
    And Ana is signed in to the portal
    When Ana claims Ben's offer
    Then the call is refused with "PW_Error_Asg_Overlap" with status 400
    And the Shift Swap still has Status "Offered"

  @card:SWP-001 @api @op:Swaps.claimSwap @guest @negative @security
  Scenario: Claim swap is refused for an offer on a shift the volunteer cannot see
    Given a shift "Board Retreat Help" with Who Can See It "Invite Only"
    And a volunteer "Ben Cole" who offered his "Board Retreat Help" Assignment
    And a volunteer "Ana Ruiz" who has no Invite for that shift
    And Ana is signed in to the portal
    When Ana claims Ben's offer by its Shift Swap Id
    Then the call is refused with "PW_Error_Not_Found" and Ana stays signed in
    And the Shift Swap still has Status "Offered"

  @card:SWP-001 @api @op:Swaps.withdrawMyOffer @guest
  Scenario: The signed-in volunteer takes back an offer nobody has claimed
    Given a volunteer "Ana Ruiz" who offered her "Saturday Food Sort" Assignment
    And Ana is signed in to the portal
    When Ana takes back her offer
    Then the Shift Swap has Status "Withdrawn"
    And the answer is a SwapOffer with status "Withdrawn"
    And Ana's Assignment is still "Confirmed"

  @card:SWP-001 @api @op:Swaps.withdrawMyOffer @guest @negative
  Scenario: Withdraw offer is refused after someone claimed it
    Given a volunteer "Ana Ruiz" who offered her "Saturday Food Sort" Assignment
    And a volunteer "Ben Cole" who claimed it
    And Ana is signed in to the portal
    When Ana takes back her offer
    Then the call is refused with "PW_Error_Swp_Already_Claimed" with status 400
    And the Shift Swap still has Status "Claimed" and Claimed By Ben

  @card:SWP-001 @api @op:Swaps.withdrawMyOffer @guest @negative @security
  Scenario: A volunteer cannot take back someone else's offer
    Given a volunteer "Ben Cole" who offered his "Saturday Food Sort" Assignment
    And a volunteer "Ana Ruiz"
    And Ana is signed in to the portal
    When Ana takes back Ben's offer by its Shift Swap Id
    Then the call is refused with "PW_Error_Swp_Not_Yours" with status 400
    And the Shift Swap still has Status "Offered"

  @card:SWP-001 @api @op:Swaps.offerMyShift @op:Swaps.listSwapOffers @op:Swaps.claimSwap @op:Swaps.withdrawMyOffer @guest @negative @security
  Scenario: Swaps swaps refuses a missing, expired, or forged session
    Given a volunteer "Ana Ruiz" with a Confirmed Assignment on "Saturday Food Sort", starting in 5 days
    And a volunteer "Ben Cole" who offered his "Pantry Greeter" Assignment
    When each of these sessions calls offerMyShift for Ana's Assignment, listSwapOffers, claimSwap for Ben's offer, and withdrawMyOffer for Ben's offer:
      | session                                                    |
      | no session                                                 |
      | a blank session                                            |
      | an expired session for Ana                                 |
      | a revoked session for Ana                                  |
      | a forged session                                           |
      | a session for Ana without the self scope (a kiosk session) |
    Then every call is refused with "PW_Error_Not_Authorized" with status 401
    And no query runs after the session check
    And no Shift Swap is created or changed

  @card:SWP-001 @api @op:Swaps.listSwapsForApproval
  Scenario: Claimed swaps waiting for a coordinator
    Given a coordinator
    And these Shift Swaps:
      | Shift Name         | Offered by | Claimed by | Status   |
      | Saturday Food Sort | Ben Cole   | Ana Ruiz   | Claimed  |
      | Pantry Greeter     | Dev Shah   | Cara Diaz  | Claimed  |
      | Warehouse Lift     | Cara Diaz  |            | Offered  |
      | Morning Delivery   | Ana Ruiz   | Ben Cole   | Approved |
    When the coordinator lists the swaps waiting for approval
    Then the answer has 2 SwapOffers: "Saturday Food Sort" claimed by Ana and "Pantry Greeter" claimed by Cara, both with status "Claimed"
    And each names who offered it and when the shift starts

  @card:SWP-001 @api @op:Swaps.listSwapsForApproval @negative @security
  Scenario: Swaps for approval shows nothing to a user without a Portwood permission set
    Given a user with no Portwood permission set
      """
      None of PW_Admin, PW_Coordinator, PW_Shift_Lead, PW_Chapter_Coordinator
      """
    And a claimed Shift Swap on "Saturday Food Sort"
    When that user lists the swaps waiting for approval
    Then the answer has no SwapOffers, or the call is refused
    And the Shift Swap is unchanged

  @card:SWP-001 @api @op:Swaps.decideSwaps
  Scenario: Approve or decline claimed swaps; approval moves the assignment and tells both people
    Given a coordinator
    And a volunteer "Ben Cole" whose "Saturday Food Sort" offer was claimed by "Ana Ruiz"
    And Eligibility.checkEligibility finds Ana eligible for "Saturday Food Sort"
    When the coordinator approves Ben's swap:
      """
      { "decision": { "swapIds": ["{Ben's swap}"], "outcome": "Approved", "note": "Thanks for trading" } }
      """
    Then Ben's Shift Swap has Status "Approved" and Approved By the coordinator
      """
      PW_Shift_Swap__c (PW_Status__c = Approved, PW_Approved_By__c = the running User)
      """
    And Ben's Assignment has Status "Cancelled" and Ana has a Confirmed Assignment on "Saturday Food Sort" with Source "Swap"
    And a PW_Assignment_Changed__e event is published for each of the two Assignments
    And a "Swap approved" email (PW_Swap_Approved) is queued for Ana and for Ben
    And the answer has a RecordResult with success true for Ben's swap

  @card:SWP-001 @api @op:Swaps.decideSwaps
  Scenario: A declined swap leaves the shift with the person who offered it
    Given a coordinator
    And a volunteer "Dev Shah" whose "Pantry Greeter" offer was claimed by "Cara Diaz"
    When the coordinator declines Dev's swap with the note "We need Dev's skills that day"
    Then Dev's Shift Swap has Status "Declined"
    And Dev's Assignment is still "Confirmed" and Cara has no Assignment on "Pantry Greeter"
    And a "Swap declined" email (PW_Swap_Declined) is queued for Cara
    And no PW_Assignment_Changed__e event is published

  @card:SWP-001 @api @op:Swaps.decideSwaps @negative
  Scenario: Approving a swap for someone no longer eligible fails for that swap only
    Given a coordinator
    And a volunteer "Ben Cole" whose "Saturday Food Sort" offer was claimed by "Ana Ruiz"
    And a volunteer "Dev Shah" whose "Pantry Greeter" offer was claimed by "Cara Diaz"
    And Ana's waiver expired after she claimed, so Eligibility.checkEligibility now blocks her (ExpiredWaiver)
    When the coordinator approves both swaps
    Then the RecordResult for Ben's swap has success false and errorKey "PW_Error_Asg_Not_Eligible"
    And Ben's Shift Swap is still "Claimed" and Ben's Assignment is still "Confirmed"
    And Dev's Shift Swap is "Approved" and Cara has a Confirmed Assignment on "Pantry Greeter"

  @card:SWP-001 @api @op:Swaps.decideSwaps @negative
  Scenario: Decide swaps is refused for more than 200 swaps
    Given a coordinator
    And 201 claimed Shift Swaps
    When the coordinator approves all 201 in one call
    Then the call is refused with "PW_Error_Too_Many"
    And every Shift Swap is still "Claimed"

  @card:SWP-001 @api @op:Swaps.decideSwaps @bulk
  Scenario: Approve 200 claimed swaps in one call
    Given a coordinator
    And 200 claimed Shift Swaps on 200 different shifts, each claimant eligible
    When the coordinator approves all 200 in one call
    Then every Shift Swap has Status "Approved"
    And 200 offered Assignments are "Cancelled" and 200 new Confirmed Assignments have Source "Swap"
    And the answer has 200 RecordResults with success true
    And the call stays within 14 SOQL queries, 4 DML statements, and 3000 ms of CPU

  @card:SWP-001 @api @op:Swaps.expireSwaps @system
  Scenario: Expire offers and claims for shifts that have started
    Given these Shift Swaps:
      | Shift Name         | Shift starts | Status   |
      | Early Sort         | 1 hour ago   | Offered  |
      | Early Delivery     | 2 hours ago  | Claimed  |
      | Saturday Food Sort | in 3 days    | Offered  |
      | Last Week Pantry   | 7 days ago   | Approved |
    When the system expires swaps as of now
    Then "Early Sort" and "Early Delivery" swaps have Status "Expired"
    And the "Saturday Food Sort" swap is still "Offered"
    And the "Last Week Pantry" swap is still "Approved"
    And the answer is 2

  @card:SWP-001 @api @op:Swaps.expireSwaps @system @bulk
  Scenario: The hourly swap expiry job expires 200 swaps in one batch
    Given 200 offered or claimed Shift Swaps on shifts that started an hour ago
      """
      Job = PW_SwapExpiryJob (hourly, batch size 200)
      """
    When PW_SwapExpiryJob runs one batch of 200 swaps
    Then all 200 Shift Swaps have Status "Expired"
    And the batch stays within the budget of Swaps.expireSwaps: 1 SOQL query, 1 DML statement, and 1000 ms of CPU

  # ---------------------------------------------------------------------------------------------
  # SWP-002 Swaps service: coverage
  # ---------------------------------------------------------------------------------------------

  @card:SWP-002 @api @op:Swaps.requestCoverage
  Scenario: Staff flag a gap; the first wave goes to the best-fit eligible volunteers
    Given a coordinator
    And a shift "Saturday Food Sort" that starts in 2 days with 6 People Needed and 4 Confirmed Assignments
    And volunteers "Ben Cole", "Cara Diaz", and "Dev Shah" who are not on the shift
    And Matching.scoreForShift ranks them Ben first, Cara second, and Dev third, with Dev marked not eligible
    When the coordinator asks for cover:
      """
      { "request": { "shiftId": "{Saturday Food Sort}", "spotsNeeded": 2, "reason": "Two people are sick" } }
      """
    Then a Coverage Request exists on the shift with Status "Open", Spots Needed 2, Waves Sent 1, and Last Wave At now
      """
      Coverage Request = PW_Coverage_Request__c (PW_Shift__c, PW_Status__c, PW_Spots_Needed__c, PW_Reason__c, PW_Waves_Sent__c, PW_Last_Wave_At__c)
      """
    And a "Cover needed" email (PW_Cover_Needed) is queued for Ben and for Cara
    And no email is queued for Dev, because he is not eligible
    And no email is queued for the 4 people already on the shift
    And the answer is a CoverageView with spotsNeeded 2, spotsFilled 0, wavesSent 1, and status "Open"

  @card:SWP-002 @api @op:Swaps.requestCoverage @negative
  Scenario: Request coverage is refused for a shift that no longer exists
    Given a coordinator
    And a shift "Old Shift" that was deleted
    When the coordinator asks for cover for 1 spot on "Old Shift"
    Then the call is refused with "PW_Error_Not_Found"
    And no Coverage Request is created

  @card:SWP-002 @api @op:Swaps.requestCoverage @negative
  Scenario: Request coverage is refused for zero spots
    Given a coordinator
    And a shift "Saturday Food Sort" that starts in 2 days
    When the coordinator asks for cover for 0 spots on "Saturday Food Sort"
    Then the call is refused with "PW_Error_Validation"
    And no Coverage Request is created
    And no email is queued

  @card:SWP-002 @api @op:Swaps.requestCoverage @negative @security
  Scenario: Request coverage changes nothing for a user without a Portwood permission set
    Given a user with no Portwood permission set
      """
      None of PW_Admin, PW_Coordinator, PW_Shift_Lead, PW_Chapter_Coordinator
      """
    And a shift "Saturday Food Sort" that starts in 2 days
    When that user asks for cover for 2 spots on "Saturday Food Sort"
    Then the call is refused
    And no Coverage Request is created
    And no email is queued

  @card:SWP-002 @api @op:Swaps.requestLedCoverage @lead
  Scenario: A shift lead flags a gap on a shift they lead
    Given a shift "Saturday Food Sort" that starts tomorrow with 6 People Needed, 5 Confirmed Assignments, and Lead Volunteer "Lee Park"
      """
      PW_Shift__c.PW_Lead_Contact__c = Lee Park
      """
    And Lee is signed in with lead tools
    And Matching.scoreForShift ranks "Ben Cole" first among eligible volunteers
    When Lee asks for cover for 1 spot on "Saturday Food Sort" with the reason "One person cancelled"
      """
      POST /services/apexrest/portwood/v1/swaps/requestLedCoverage  { "session": "<Lee's lead session key>", "request": { "shiftId": "{Saturday Food Sort}", "spotsNeeded": 1, "reason": "One person cancelled" } }
      """
    Then a Coverage Request exists on the shift with Status "Open", Spots Needed 1, Waves Sent 1, and Requested By Lee
      """
      PW_Coverage_Request__c.PW_Requested_By__c = Lee Park (Contact)
      """
    And a "Cover needed" email (PW_Cover_Needed) is queued for Ben
    And the answer is a CoverageView with status "Open"

  @card:SWP-002 @api @op:Swaps.requestLedCoverage @lead @negative @security
  Scenario: A shift lead cannot flag a gap on a shift they do not lead
    Given a shift "Pantry Greeter" whose Lead Volunteer is "Dev Shah"
    And a shift lead "Lee Park" who leads other shifts but not "Pantry Greeter"
    And Lee is signed in with lead tools
    When Lee asks for cover for 1 spot on "Pantry Greeter"
    Then the call is refused with "PW_Error_Hrs_Not_Your_Shift" with status 400
    And no Coverage Request is created
    And no email is queued

  @card:SWP-002 @api @op:Swaps.requestLedCoverage @lead @negative
  Scenario: A shift lead's cover request is refused for zero spots
    Given a shift "Saturday Food Sort" whose Lead Volunteer is "Lee Park"
    And Lee is signed in with lead tools
    When Lee asks for cover for 0 spots on "Saturday Food Sort"
    Then the call is refused with "PW_Error_Validation" with status 400
    And no Coverage Request is created

  @card:SWP-002 @api @op:Swaps.requestLedCoverage @lead @negative @security
  Scenario: Swaps coverage refuses a missing, expired, or forged session
    Given a shift "Saturday Food Sort" whose Lead Volunteer is "Lee Park"
    When each of these sessions asks for cover for 1 spot on "Saturday Food Sort":
      | session                                                         |
      | no session                                                      |
      | a blank session                                                 |
      | an expired lead session for Lee                                 |
      | a revoked lead session for Lee                                  |
      | a forged session                                                |
      | a session for Lee without the lead scope (a Magic Link session) |
    Then every call is refused with "PW_Error_Not_Authorized" with status 401
    And no query runs after the session check
    And no Coverage Request is created

  @card:SWP-002 @api @op:Swaps.listCoverage
  Scenario: Coverage requests and their waves
    Given a coordinator
    And these Coverage Requests:
      | Shift Name         | Shift starts | Spots Needed | Waves Sent | Status    |
      | Saturday Food Sort | in 2 days    | 2            | 2          | Open      |
      | Pantry Greeter     | in 3 days    | 1            | 1          | Filled    |
      | Warehouse Lift     | in 4 days    | 3            | 0          | Cancelled |
    When the coordinator lists coverage with statuses Open and Filled for the next 7 days
    Then the answer has 2 CoverageViews: "Saturday Food Sort" with wavesSent 2 and status "Open", and "Pantry Greeter" with status "Filled"
    And each CoverageView has spotsNeeded, spotsFilled, and the shift's start
    And "Warehouse Lift" is not listed

  @card:SWP-002 @api @op:Swaps.listCoverage @negative
  Scenario: List coverage is refused when the date range ends before it starts
    Given a coordinator
    When the coordinator lists Open coverage from 7 days from now back to today
    Then the call is refused with "PW_Error_Validation"

  @card:SWP-002 @api @op:Swaps.sendCoverageWaves @system
  Scenario: Send the next wave for open coverage requests whose wait has passed
    Given a shift "Saturday Food Sort" that starts in 2 days with an Open Coverage Request for 2 spots
    And the request's first wave went to "Ben Cole" and "Cara Diaz" long enough ago that its wait has passed, and neither took the shift
    And Matching.scoreForShift ranks "Dev Shah" next among eligible volunteers
    And a shift "Pantry Greeter" with an Open Coverage Request whose last wave went out 1 minute ago
    When the system sends coverage waves as of now
    Then the "Saturday Food Sort" request has Waves Sent 2 and Last Wave At now
    And a "Cover needed" email (PW_Cover_Needed) is queued for Dev
    And no new email is queued for Ben or Cara
    And the "Pantry Greeter" request still has its old Waves Sent and Last Wave At
    And the answer is 1

  @card:SWP-002 @api @op:Swaps.sendCoverageWaves @system
  Scenario: A coverage request closes once its shift is filled
    Given a shift "Saturday Food Sort" with an Open Coverage Request for 1 spot whose wait has passed
    And "Ben Cole" took the open spot after the first wave
    When the system sends coverage waves as of now
    Then the Coverage Request has Status "Filled" and Filled By Ben
    And no new wave is sent for it

  @card:SWP-002 @api @op:Swaps.sendCoverageWaves @system @bulk
  Scenario: The coverage wave job handles 200 open requests in one run
    Given 200 shifts that start in 2 days, each with an Open Coverage Request whose wait has passed
      """
      Job = PW_CoverageWaveJob (every 30 minutes, batch size 50); the job's batches together cover all 200
      """
    And Matching.scoreForShift ranks at least one eligible volunteer for each shift
    When PW_CoverageWaveJob runs over the 200 requests
    Then each of the 200 Coverage Requests has one more Waves Sent
    And each batch stays within the budget of Swaps.sendCoverageWaves: 14 SOQL queries, 2 DML statements, and 10000 ms of CPU

  @card:SWP-002 @api @op:Swaps.runAutoFill @system
  Scenario: Nightly, offer open shifts in the next hours to the best-fit volunteers in ranked waves
    Given auto-fill is turned on in Portwood Settings
      """
      PW_Settings__mdt.Default.PW_Auto_Fill_Enabled__c = true, PW_Auto_Fill_Hours__c = 72
      """
    And a shift "Sunday Pantry" that starts in 30 hours with 2 Open Spots
    And a shift "Next Month Sort" that starts in 20 days with 3 Open Spots
    And a shift "Full Shift" that starts in 40 hours with 0 Open Spots
    And Matching.scoreForShift ranks "Ana Ruiz" and "Ben Cole" as the best-fit eligible volunteers for "Sunday Pantry"
    When the system runs auto-fill for the next 72 hours
    Then an "Open shift near you" email (PW_Open_Shift_Offer) is queued for Ana and for Ben, about "Sunday Pantry"
    And no email is about "Next Month Sort" or "Full Shift"
    And the answer is 1, the number of shifts offered

  @card:SWP-002 @api @op:Swaps.runAutoFill @system @negative
  Scenario: Auto-fill is refused when the org turned it off
    Given auto-fill is turned off in Portwood Settings
    And a shift "Sunday Pantry" that starts in 30 hours with 2 Open Spots
    When the system runs auto-fill for the next 72 hours
    Then the call is refused with "PW_Error_Feature_Off"
    And no email is queued

  @card:SWP-002 @api @op:Swaps.runAutoFill @system @bulk
  Scenario: The nightly auto-fill job offers 200 open shifts
    Given auto-fill is turned on in Portwood Settings
    And 200 shifts that start in the next 72 hours, each with open spots
      """
      Job = PW_AutoFillJob (nightly 18:00, batch size 50); the job's batches together cover all 200
      """
    And Matching.scoreForShift ranks at least one eligible volunteer for each shift
    When PW_AutoFillJob runs over the 200 shifts
    Then each of the 200 shifts has at least one "Open shift near you" email (PW_Open_Shift_Offer) queued
    And each batch stays within the budget of Swaps.runAutoFill: 14 SOQL queries, 2 DML statements, and 10000 ms of CPU

  @card:SWP-002 @api @op:Swaps.requestCoverage @bulk
  Scenario: A cover request ranks 200 candidates inside its budget
    Given a coordinator
    And a shift "Saturday Food Sort" that starts in 2 days with 2 open spots
    And 200 volunteers whom Matching.scoreForShift ranks for the shift
    When the coordinator asks for cover for 2 spots on "Saturday Food Sort"
    Then a Coverage Request exists with Waves Sent 1
    And the call stays within 12 SOQL queries, 2 DML statements, and 5000 ms of CPU

  # ---------------------------------------------------------------------------------------------
  # SWP-003 Approve swaps and find cover (Console screen)
  # ---------------------------------------------------------------------------------------------

  @card:SWP-003 @api @ui @op:Swaps.listSwapsForApproval @op:Swaps.decideSwaps
  Scenario: A coordinator approves a swap and both schedules change
    Given a coordinator has the Console open on Swaps
      """
      {{org}}/lightning/n/PW_Console#/swaps
      """
    And a volunteer "Ben Cole" whose "Saturday Food Sort" offer was claimed by "Ana Ruiz", who is eligible
    When the coordinator checks Ben's swap and clicks Approve
    Then the swap leaves the waiting list and the screen says 1 swap was approved
    And Ana has a Confirmed Assignment on "Saturday Food Sort" and Ben's Assignment is "Cancelled"
    And Ana's portal schedule shows "Saturday Food Sort" and Ben's no longer does
    And a "Swap approved" email (PW_Swap_Approved) is queued for Ana and for Ben

  @card:SWP-003 @api @ui @op:Swaps.decideSwaps @negative
  Scenario: Approving a swap for someone no longer eligible says why on the screen
    Given a coordinator has the Console open on Swaps
    And a volunteer "Ben Cole" whose "Warehouse Lift" offer was claimed by "Ana Ruiz", who has since lost her "Safe Lifting" credential
    When the coordinator checks Ben's swap and clicks Approve
    Then the step shows the message for "PW_Error_Asg_Not_Eligible" next to Ben's swap
    And Ben's swap stays on the waiting list

  @card:SWP-003 @api @ui @op:Swaps.requestCoverage @op:Swaps.listCoverage
  Scenario: A cover request reaches the best matches first
    Given a coordinator has the Console open on Swaps
    And a shift "Saturday Food Sort" that starts in 2 days with 2 open spots
    And Matching.scoreForShift ranks "Ben Cole" and "Cara Diaz" highest among eligible volunteers, and "Dev Shah" lower
    When the coordinator clicks Find cover on "Saturday Food Sort", asks for 2 people, and confirms
    Then the Coverage tab shows one Open request for "Saturday Food Sort" with 1 wave sent
    And a "Cover needed" email (PW_Cover_Needed) is queued for Ben and for Cara
    And no email is queued for Dev in the first wave

  @card:SWP-003 @api @ui @op:Swaps.requestCoverage @negative
  Scenario: Find cover with no number of people says what to fix
    Given a coordinator has the Console open on Swaps
    And a shift "Saturday Food Sort" that starts in 2 days
    When the coordinator clicks Find cover on "Saturday Food Sort", asks for 0 people, and confirms
    Then the step shows the message for "PW_Error_Validation"
    And no Coverage Request is created

  @card:SWP-003 @api @ui @op:Swaps.listCoverage
  Scenario: A filled cover request closes
    Given a coordinator has the Console open on Swaps
    And a shift "Saturday Food Sort" with an Open Coverage Request for 1 spot
    And "Ben Cole" took the open spot, and the next coverage wave run marked the request Filled
    When the coordinator opens the Coverage tab and shows Open and Filled requests
    Then "Saturday Food Sort" shows as Filled, with 1 of 1 spots filled
    And it is not in the list of Open requests

  @card:SWP-003 @ui @op:Swaps.listSwapsForApproval @bulk
  Scenario: A list of 200 swaps waiting for approval stays usable
    Given a coordinator has the Console open on Swaps
    And 200 claimed Shift Swaps
    When the coordinator opens the waiting list
    Then the list shows the swaps a page at a time, sorted by shift start
    And the coordinator can reach every page and every row with the keyboard alone

  @card:SWP-003 @ui @a11y
  Scenario: The Swaps screen works with the keyboard alone
    Given a coordinator has the Console open on Swaps
    When the coordinator approves a swap and asks for cover using only the keyboard
    Then every control is reachable with Tab and shows a visible focus ring
    And axe finds no WCAG 2.1 AA violations on the screen, the Find cover box, or the Coverage tab

  # ---------------------------------------------------------------------------------------------
  # SWP-004 Swap a shift (portal page)
  # ---------------------------------------------------------------------------------------------

  @card:SWP-004 @api @ui @op:Swaps.offerMyShift @op:Swaps.listSwapOffers @op:Swaps.claimSwap @guest
  Scenario: A volunteer offers a shift and another claims it
    Given Portwood Settings has Approve Swaps Automatically false
    And a shift "Saturday Food Sort" that starts in 5 days
    And a volunteer "Ben Cole" with a Confirmed Assignment on it
    And a volunteer "Ana Ruiz" who is eligible for it and free at that time
    And Ben is signed in to the portal
    When Ben taps Offer to swap on "Saturday Food Sort" in My schedule, and then Ana, signed in to the portal, opens Swaps and taps Take this shift on it
      """
      {{site}}/#/swaps
      """
    Then Ana sees that her claim is waiting for a coordinator
    And Ben's swap has Status "Claimed" and Claimed By Ana
    And Ben's My schedule still shows "Saturday Food Sort" until the swap is approved

  @card:SWP-004 @api @ui @op:Swaps.claimSwap @guest
  Scenario: A claim needs approval when the org says so
    Given Portwood Settings has Approve Swaps Automatically false
    And a volunteer "Ben Cole" who offered his "Saturday Food Sort" Assignment
    And a volunteer "Ana Ruiz" who is eligible for it
    And Ana is signed in to the portal with Swaps open
    When Ana taps Take this shift on "Saturday Food Sort"
    Then Ana sees "Waiting for approval" on the shift
    And "Saturday Food Sort" is not in Ana's My schedule yet
    And the coordinator's Swaps screen lists the claim

  @card:SWP-004 @api @ui @op:Swaps.claimSwap @guest
  Scenario: A claim is booked at once when the org approves swaps automatically
    Given Portwood Settings has Approve Swaps Automatically true
    And a volunteer "Ben Cole" who offered his "Saturday Food Sort" Assignment
    And a volunteer "Ana Ruiz" who is eligible for it
    And Ana is signed in to the portal with Swaps open
    When Ana taps Take this shift on "Saturday Food Sort"
    Then Ana sees that the shift is hers
    And "Saturday Food Sort" is in Ana's My schedule

  @card:SWP-004 @api @ui @op:Swaps.withdrawMyOffer @guest
  Scenario: An offer can be taken back before it is claimed
    Given a volunteer "Ben Cole" who offered his "Saturday Food Sort" Assignment and nobody claimed it
    And Ben is signed in to the portal with Swaps open
    When Ben taps Take back on his "Saturday Food Sort" offer
    Then Ben's offer no longer shows on Swaps
    And Ben's swap has Status "Withdrawn"
    And "Saturday Food Sort" is still in Ben's My schedule

  @card:SWP-004 @api @ui @op:Swaps.offerMyShift @guest @negative
  Scenario: A shift that starts too soon cannot be offered
    Given a volunteer "Ana Ruiz" with a Confirmed Assignment on "Morning Delivery", which starts in 1 hour
    And Ana is signed in to the portal with My schedule open
    When Ana taps Offer to swap on "Morning Delivery"
    Then the step shows the message for "PW_Error_Swp_Too_Late"
    And no Shift Swap is created

  @card:SWP-004 @api @ui @op:Swaps.claimSwap @guest @negative
  Scenario: A shift someone else just claimed says so
    Given a volunteer "Ben Cole" who offered his "Saturday Food Sort" Assignment
    And Ana is signed in to the portal with Swaps open, showing Ben's offer
    And "Cara Diaz" claims the offer before Ana taps
    When Ana taps Take this shift on "Saturday Food Sort"
    Then the step shows the message for "PW_Error_Swp_Already_Claimed"
    And the offer leaves Ana's list

  @card:SWP-004 @ui @guest @security
  Scenario: Swaps sends a signed-out visitor to Sign in
    Given nobody is signed in to the portal
    When a visitor opens Swaps
    Then the portal shows Sign in
    And no signed-in operation is called

  @card:SWP-004 @ui @op:Swaps.listSwapOffers @guest @negative @security
  Scenario: An expired session on Swaps goes back to Sign in
    Given Ana is signed in to the portal
    And Ana's session expires while Swaps is open
    When Ana reloads Swaps
    Then listSwapOffers answers status 401
    And the portal clears the stored session and shows Sign in
    And the session key never appears in the page address, in the browser history, or in a log line

  @card:SWP-004 @ui @op:Swaps.listSwapOffers @guest @bulk
  Scenario: A list of 200 offered shifts stays usable
    Given 200 offered shifts that Ana is eligible to claim
    And Ana is signed in to the portal
    When Ana opens Swaps
    Then the list shows the offers a page at a time, sorted by shift start
    And Ana can reach every page and every Take this shift button with the keyboard alone

  @card:SWP-004 @ui @guest @a11y
  Scenario: Swaps works on a phone, zoomed in, and with the keyboard alone
    Given Ana is signed in to the portal
    When Ana opens Swaps at 320 pixels wide, and again with the browser zoomed to 200%
    Then nothing is cut off and nothing scrolls sideways
    And every control is reachable with Tab and shows a visible focus ring
    And axe finds no WCAG 2.1 AA violations

  @card:SWP-006 @api @op:Swaps.sendCoverageWaves @system @bulk
  Scenario: A coverage wave for 50 shifts scores them all in one call
    Given 50 open Coverage Requests whose wait has passed, on 50 different Shifts
    And 400 Active volunteers
    When PW_CoverageWaveJob runs one batch
    Then Matching.scoreForShifts is called once for the 50 shifts, and Messaging.sendTemplated once for every email
    And the batch stays within 14 SOQL queries and 2 DML statements

  @card:SWP-006 @api @op:Swaps.requestCoverage
  Scenario: A coverage email opens that shift on the portal
    Given the Portal Address is "https://volunteer.example.org"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a Shift "Monday Sort" that starts on 2027-03-01 at 09:00 in the org's time zone
    When "Casey Coordinator" calls Swaps.requestCoverage for "Monday Sort"
    Then each PW_Cover_Needed email's claimLink is "https://volunteer.example.org/#/shifts?shift=" followed by the Id of "Monday Sort" and "&on=2027-03-01"

  @card:SWP-007 @api @op:Swaps.runAutoFill @system
  Scenario: Auto-fill skips shifts the portal does not show
    Given auto-fill is turned on in Portwood Settings
    And shifts with open spots in the next 72 hours: "Sunday Pantry" (its program and role show on the portal, Public), "Board Prep" (its program does not show on the portal), "Donor Gala" (its role is Invite Only), and "Coat Drive" (the shift itself is Invite Only)
    And Matching.scoreForShift ranks "Ana Ruiz" as a best-fit eligible volunteer for each of them
    When the system runs auto-fill for the next 72 hours
    Then Ana gets an "Open shift near you" email (PW_Open_Shift_Offer) about "Sunday Pantry" only
    And the answer is 1, the number of shifts offered

  @card:SWP-007 @api @op:Swaps.runAutoFill @system @bulk
  Scenario: Auto-fill never asks Messaging for more than 200 emails in one call
    Given auto-fill is turned on in Portwood Settings, and People per Coverage Round is 30
    And 10 shifts in the next 72 hours with open spots, each with at least 30 best-fit eligible volunteers
    When PW_AutoFillJob runs
    Then each batch holds at most 6 shifts, the smaller of 50 and 200 divided by 30
    And no Messaging.sendTemplated call carries more than 200 sends
    And every one of the 10 shifts is offered, the ones that did not fit a batch in a later one
