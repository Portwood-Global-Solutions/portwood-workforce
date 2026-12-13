// Regression script for WTL-001 (API, through the Apex REST resources): Waitlist service.
// Skeleton written by tools/generators/regression from the @card:WTL-001 scenarios in
// score/acceptance/wtl.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('WTL-001 Waitlist service', () => {
    test.fixme('List the line for a shift in order @card:WTL-001', { tag: '@api' }, async () => {
        // Tags: @card:WTL-001 @api @op:Waitlist.listWaitlist
        // Given a coordinator
        // And a Shift "Saturday Food Sort" with 2 People Needed and 2 Confirmed Assignments
        // And these people are waiting for the shift:
        //   | Person    | Status     | Waitlist Position | Requested         |
        //   | Ana Ruiz  | Waitlisted | 1                 | 3 days ago        |
        //   | Ben Cole  | Waitlisted | 2                 | 2 days ago        |
        //   | Cara Diaz | Waitlisted | 3                 | yesterday         |
        // And the waitlist rows are these Assignment fields
        //   """
        //   Shift = PW_Shift__c (PW_Capacity__c = 2)
        //   Assignment = PW_Assignment__c (PW_Shift__c, PW_Contact__c, PW_Status__c = Waitlisted, PW_Waitlist_Position__c, CreatedDate = Requested)
        //   """
        // And Eligibility.checkEligibility answers that Ana and Cara may take the shift and Ben may not
        // When the coordinator lists the waitlist for "Saturday Food Sort"
        // Then the answer has 3 WaitlistEntries in this order: Ana at position 1, Ben at position 2, Cara at position 3
        // And each entry carries the person's Assignment Id, Contact Id, name, and the time they asked
        // And Ana's and Cara's entries have stillEligible true and Ben's has stillEligible false
    });

    test.fixme('The waitlist for a shift that was deleted is refused @card:WTL-001', { tag: '@api' }, async () => {
        // Tags: @card:WTL-001 @api @op:Waitlist.listWaitlist @negative
        // Given a coordinator
        // And a Shift "Old Shift" that was deleted
        // When the coordinator lists the waitlist for "Old Shift"
        // Then the call is refused with "PW_Error_Not_Found"
    });

    test.fixme(
        'The waitlist shows nothing to a user without a Portwood permission set @card:WTL-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:WTL-001 @api @op:Waitlist.listWaitlist @negative @security
            // Given a user with no Portwood permission set
            //   """
            //   None of PW_Admin, PW_Coordinator, PW_Shift_Lead, PW_Chapter_Coordinator
            //   """
            // And a full Shift "Saturday Food Sort" with Ana Ruiz waitlisted at position 1
            // When that user lists the waitlist for "Saturday Food Sort"
            // Then the call is refused with "PW_Error_Not_Found"
            // And no waitlist entry is in the answer
            // And Ana's Assignment is unchanged
        }
    );

    test.fixme(
        'Fill open spots on these shifts from their waitlists, skipping anyone no longer eligible @card:WTL-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:WTL-001 @api @op:Waitlist.promoteNext @system
            // Given a Shift "Saturday Food Sort" with 3 People Needed and 2 Confirmed Assignments, so 1 spot is open
            // And Ana Ruiz waitlisted at position 1, Ben Cole at position 2, and Cara Diaz at position 3
            // And Eligibility.checkEligibility answers that Ana may not take the shift because her waiver expired, and Ben and Cara may
            //   """
            //   Ana's EligibilityResult: eligible = false, reasons = [ { code: ExpiredWaiver, blocking: true } ]
            //   """
            // When the system promotes the next people on "Saturday Food Sort"
            // Then Ben's Assignment has Status "Confirmed", Source unchanged, and no Waitlist Position
            // And Ana's Assignment is still "Waitlisted" and was not given the spot
            // And Cara's Assignment is still "Waitlisted" at position 2, and Ana is at position 1
            // And the answer has one PromotionResult for the shift with Ben's Assignment promoted, Ana's Assignment skipped, and openSpotsLeft 0
            // And a "Waitlist spot confirmed" email (PW_Waitlist_Promoted) is queued for Ben
            // And a "Waitlist skipped" email (PW_Waitlist_Skipped) is queued for Ana, saying her waiver expired
            // And a PW_Assignment_Changed__e event is published for Ben's Assignment with Change "Promoted", Old Status "Waitlisted", and New Status "Confirmed"
            //   """
            //   PW_Assignment_Changed__e (PW_Record_Id__c = Ben's Assignment, PW_Shift_Id__c, PW_Contact_Id__c = Ben, PW_Change_Type__c = Promoted, PW_Old_Status__c = Waitlisted, PW_New_Status__c = Confirmed)
            //   """
        }
    );

    test.fixme('Promotion never fills a shift past its People Needed @card:WTL-001', { tag: '@api' }, async () => {
        // Tags: @card:WTL-001 @api @op:Waitlist.promoteNext @system
        // Given a Shift "Saturday Food Sort" with 2 People Needed and 2 Confirmed Assignments
        // And Ana Ruiz and Ben Cole waitlisted at positions 1 and 2, both eligible
        // When the system promotes the next people on "Saturday Food Sort"
        // Then Ana's and Ben's Assignments are still "Waitlisted"
        // And the shift still has 2 Confirmed Assignments and 0 Open Spots
        // And the answer has a PromotionResult with no promoted Assignments and openSpotsLeft 0
        // And no email is queued
        // And no PW_Assignment_Changed__e event is published
    });

    test.fixme(
        'Two open spots go to the first two eligible people in line @card:WTL-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:WTL-001 @api @op:Waitlist.promoteNext @system
            // Given a Shift "Saturday Food Sort" with 4 People Needed and 2 Confirmed Assignments
            // And Ana Ruiz, Ben Cole, and Cara Diaz waitlisted at positions 1, 2, and 3, all eligible
            // When the system promotes the next people on "Saturday Food Sort"
            // Then Ana's and Ben's Assignments have Status "Confirmed"
            // And Cara's Assignment is still "Waitlisted" at position 1
            // And the answer has openSpotsLeft 0
        }
    );

    test.fixme('Promote next is refused for more than 50 shifts @card:WTL-001', { tag: '@api' }, async () => {
        // Tags: @card:WTL-001 @api @op:Waitlist.promoteNext @system @negative
        // Given 51 Shifts, each with one open spot and one waitlisted person
        // When the system promotes the next people on all 51 shifts in one call
        // Then the call is refused with "PW_Error_Too_Many"
        // And no Assignment changes
    });

    test.fixme('Promote the next person on 50 shifts in one call @card:WTL-001', { tag: '@api' }, async () => {
        // Tags: @card:WTL-001 @api @op:Waitlist.promoteNext @system @bulk
        // Given 50 Shifts, each with 1 open spot and 2 eligible waitlisted people
        // When the system promotes the next people on all 50 shifts in one call
        // Then on each shift the person at position 1 has Status "Confirmed" and the other is at position 1 of the waitlist
        // And 50 "Waitlist spot confirmed" email (PW_Waitlist_Promoted)s are queued
        // And 50 PW_Assignment_Changed__e events are published
        // And Eligibility.checkEligibility is called once
        // And the call stays within 14 SOQL queries, 3 DML statements, and 5000 ms of CPU
    });

    test.fixme(
        'Staff move chosen people off the waitlist onto the shift, even past the line order @card:WTL-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:WTL-001 @api @op:Waitlist.promoteManually
            // Given a coordinator
            // And a Shift "Saturday Food Sort" with 3 People Needed and 2 Confirmed Assignments
            // And Ana Ruiz waitlisted at position 1 and Ben Cole at position 2
            // When the coordinator promotes Ben's Assignment by hand
            // Then Ben's Assignment has Status "Confirmed" and no Waitlist Position
            // And Ana's Assignment is still "Waitlisted" at position 1
            // And the answer has a PromotionResult with Ben's Assignment promoted and openSpotsLeft 0
            // And a "Waitlist spot confirmed" email (PW_Waitlist_Promoted) is queued for Ben
            // And a PW_Assignment_Changed__e event is published for Ben's Assignment with New Status "Confirmed"
        }
    );

    test.fixme(
        'Promote manually is refused: That person is not on the waitlist for this shift @card:WTL-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:WTL-001 @api @op:Waitlist.promoteManually @negative
            // Given a coordinator
            // And a Shift "Saturday Food Sort" with 3 People Needed
            // And Dev Shah with a "Confirmed" Assignment on the shift
            // When the coordinator promotes Dev's Assignment by hand
            // Then the call is refused with "PW_Error_Wtl_Not_Waitlisted"
            // And Dev's Assignment is unchanged
            // And no email is queued
        }
    );

    test.fixme(
        'Promote manually is refused when the shift is already full @card:WTL-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:WTL-001 @api @op:Waitlist.promoteManually @negative
            // Given a coordinator
            // And a Shift "Saturday Food Sort" with 2 People Needed and 2 Confirmed Assignments
            // And Ana Ruiz waitlisted at position 1
            // When the coordinator promotes Ana's Assignment by hand
            // Then the call is refused with "PW_Error_Asg_Shift_Full"
            // And Ana's Assignment is still "Waitlisted" at position 1
            // And the shift still has 2 Confirmed Assignments
        }
    );

    test.fixme('Promote manually is refused with no Assignments @card:WTL-001', { tag: '@api' }, async () => {
        // Tags: @card:WTL-001 @api @op:Waitlist.promoteManually @negative
        // Given a coordinator
        // When the coordinator promotes an empty list of Assignments by hand
        // Then the call is refused with "PW_Error_Validation"
    });

    test.fixme('Promote 200 people by hand in one call @card:WTL-001', { tag: '@api' }, async () => {
        // Tags: @card:WTL-001 @api @op:Waitlist.promoteManually @bulk
        // Given a coordinator
        // And 200 Shifts, each with 1 open spot and 1 waitlisted person
        // When the coordinator promotes all 200 waitlisted Assignments by hand in one call
        // Then all 200 Assignments have Status "Confirmed"
        // And 200 "Waitlist spot confirmed" email (PW_Waitlist_Promoted)s are queued
        // And the call stays within 12 SOQL queries, 3 DML statements, and 3000 ms of CPU
    });

    test.fixme('Staff put the line for one shift in a new order @card:WTL-001', { tag: '@api' }, async () => {
        // Tags: @card:WTL-001 @api @op:Waitlist.reorderWaitlist
        // Given a coordinator
        // And a full Shift "Saturday Food Sort" with Ana Ruiz at position 1, Ben Cole at position 2, and Cara Diaz at position 3
        // When the coordinator reorders the waitlist for "Saturday Food Sort" as Cara, Ana, Ben
        //   """
        //   { "shiftId": "{Saturday Food Sort}", "orderedAssignmentIds": ["{Cara's Assignment}", "{Ana's Assignment}", "{Ben's Assignment}"] }
        //   """
        // Then Cara's Waitlist Position is 1, Ana's is 2, and Ben's is 3
        // And the answer has 3 WaitlistEntries in that order
        // And every Assignment is still "Waitlisted"
        // And no email is queued
    });

    test.fixme(
        'Reorder waitlist is refused: The waitlist changed while you were sorting it. Reload and try again @card:WTL-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:WTL-001 @api @op:Waitlist.reorderWaitlist @negative
            // Given a coordinator
            // And a full Shift "Saturday Food Sort" with Ana Ruiz, Ben Cole, and Cara Diaz waitlisted at positions 1, 2, and 3
            // And Dev Shah joined the waitlist at position 4 after the coordinator loaded it
            // When the coordinator reorders the waitlist as Cara, Ana, Ben, leaving out Dev
            // Then the call is refused with "PW_Error_Wtl_Order_Mismatch"
            // And Ana is still at position 1, Ben at 2, Cara at 3, and Dev at 4
        }
    );

    test.fixme(
        'Reorder waitlist is refused when a person from another shift is in the list @card:WTL-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:WTL-001 @api @op:Waitlist.reorderWaitlist @negative
            // Given a coordinator
            // And a full Shift "Saturday Food Sort" with Ana Ruiz and Ben Cole waitlisted at positions 1 and 2
            // And a full Shift "Sunday Food Sort" with Cara Diaz waitlisted at position 1
            // When the coordinator reorders the "Saturday Food Sort" waitlist as Cara, Ben, Ana
            // Then the call is refused with "PW_Error_Wtl_Order_Mismatch"
            // And no Waitlist Position changes on either shift
        }
    );

    test.fixme(
        'Reorder waitlist is refused when one person is listed twice @card:WTL-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:WTL-001 @api @op:Waitlist.reorderWaitlist @negative
            // Given a coordinator
            // And a full Shift "Saturday Food Sort" with Ana Ruiz and Ben Cole waitlisted at positions 1 and 2
            // When the coordinator reorders the waitlist as Ben, Ben, Ana
            // Then the call is refused with "PW_Error_Validation"
            // And no Waitlist Position changes
        }
    );

    test.fixme('Reorder a waitlist of 200 people in one call @card:WTL-001', { tag: '@api' }, async () => {
        // Tags: @card:WTL-001 @api @op:Waitlist.reorderWaitlist @bulk
        // Given a coordinator
        // And a full Shift "Big Day" with 200 people waitlisted at positions 1 to 200
        // When the coordinator reorders the waitlist in reverse order
        // Then the person who was at position 200 is at position 1 and the person who was at position 1 is at position 200
        // And the call stays within 2 SOQL queries, 1 DML statement, and 800 ms of CPU
    });

    test.fixme('Tell the signed-in person their place in line for a shift @card:WTL-001', { tag: '@api' }, async () => {
        // Tags: @card:WTL-001 @api @op:Waitlist.getMyWaitlistPlace @guest
        // Given a full Shift "Saturday Food Sort" with Ben Cole at position 1, Cara Diaz at position 2, and Ana Ruiz at position 3
        // And Ana is signed in to the portal
        // When Ana asks for her place in line for "Saturday Food Sort"
        //   """
        //   POST /services/apexrest/portwood/v1/waitlist/getMyWaitlistPlace  { "session": "<Ana's session key>", "shiftId": "{Saturday Food Sort}" }
        //   """
        // Then the answer is a MyWaitlistPlace with Ana's Assignment Id, the shift Id, position 3, and aheadOfYou 2
        // And the answer has no names of the people ahead of her
    });

    test.fixme("A volunteer cannot learn someone else's place in line @card:WTL-001", { tag: '@api' }, async () => {
        // Tags: @card:WTL-001 @api @op:Waitlist.getMyWaitlistPlace @guest @negative @security
        // Given a full Shift "Saturday Food Sort" with Ben Cole waitlisted at position 1
        // And Ana Ruiz has no Assignment on the shift
        // And Ana is signed in to the portal
        // When Ana asks for her place in line for "Saturday Food Sort"
        // Then the call is refused with "PW_Error_Wtl_Not_Waitlisted" with status 400
        // And the answer holds nothing about Ben's Assignment or position
    });

    test.fixme(
        "A volunteer cannot name another person's Assignment to read a place in line @card:WTL-001",
        { tag: '@api' },
        async () => {
            // Tags: @card:WTL-001 @api @op:Waitlist.getMyWaitlistPlace @guest @negative @security
            // Given a full Shift "Saturday Food Sort" with Ben Cole waitlisted at position 1
            // And Ana is signed in to the portal
            // When Ana asks for her place in line with Ben's Contact Id added to the request body
            //   """
            //   { "session": "<Ana's session key>", "shiftId": "{Saturday Food Sort}", "contactId": "{Ben Cole}" }
            //   """
            // Then the call is refused with status 400, because the body has a field the operation does not take
            // And the answer holds nothing about Ben's position
        }
    );

    test.fixme(
        'Waitlist core refuses a missing, expired, or forged session @card:WTL-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:WTL-001 @api @op:Waitlist.getMyWaitlistPlace @guest @negative @security
            // Given a full Shift "Saturday Food Sort" with Ana Ruiz waitlisted at position 1
            // When each of these sessions asks for Ana's place in line for "Saturday Food Sort":
            //   | session                                                    |
            //   | no session                                                 |
            //   | a blank session                                            |
            //   | an expired session for Ana                                 |
            //   | a revoked session for Ana                                  |
            //   | a forged session                                           |
            //   | a session for Ana without the self scope (a kiosk session) |
            // Then every call is refused with "PW_Error_Not_Authorized" with status 401
            // And no query runs after the session check
        }
    );
});
