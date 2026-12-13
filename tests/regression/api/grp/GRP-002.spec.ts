// Regression script for GRP-002 (API, through the Apex REST resources): Groups service: team days.
// Skeleton written by tools/generators/regression from the @card:GRP-002 scenarios in
// score/acceptance/grp.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('GRP-002 Groups service: team days', () => {
    test.fixme('A company asks for a team day from the public form @card:GRP-002', { tag: '@api' }, async () => {
        // Tags: @card:GRP-002 @api @op:Groups.requestTeamDay @public
        // Given no session
        // And no Team Day Request exists for "Acme Logistics"
        // When someone sends the team day form for "Acme Logistics" from "Pat Morgan", "pat.morgan@example.com", for 12 people, any day from 30 to 37 days from today, with interests "Outdoor work is fine"
        //   """
        //   request = { companyName: "Acme Logistics", contactName: "Pat Morgan", contactEmail: "pat.morgan@example.com",
        //               headcount: 12, earliestDate: <today+30>, latestDate: <today+37>, interests: "Outdoor work is fine" }
        //   Team Day Request = PW_Team_Day_Request__c (PW_Company_Name__c, PW_Requester_Name__c, PW_Requester_Email__c,
        //                      PW_Headcount__c, PW_Earliest_Date__c, PW_Latest_Date__c, PW_Interests__c, PW_Status__c)
        //   """
        // Then a Team Day Request exists with Company Name "Acme Logistics", Requester Name "Pat Morgan", Requester Email "pat.morgan@example.com", Headcount 12, Interests "Outdoor work is fine", and Status "New"
        // And its Earliest Date is 30 days from today and its Latest Date is 37 days from today
        // And no Contact is created
        // And a PW_Team_Day_Received email is queued to "pat.morgan@example.com"
        // And a PW_Team_Day_New email is queued to the Help Email in Portwood Settings
        // And the rate limit bucket for that email and IP counts one more request
        // And the answer is accepted true with a thank-you messageKey, and holds no other fields
    });

    test.fixme(
        'Request team day is refused when the email is not an email address @card:GRP-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:GRP-002 @api @op:Groups.requestTeamDay @public @negative
            // Given no session
            // When someone sends the team day form for "Acme Logistics" with contactEmail "pat at acme" and headcount 12
            // Then the call is refused with "PW_Error_Validation" and status 400
            // And no Team Day Request is created
        }
    );

    test.fixme(
        'Request team day is refused past the limit for one email and IP @card:GRP-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:GRP-002 @api @op:Groups.requestTeamDay @public @negative @security
            // Given no session
            // And Portwood Settings has Team Day Requests per Day 3, the default
            // And 3 team day requests were already sent today from "pat.morgan@example.com"
            // When someone sends the team day form again from "pat.morgan@example.com"
            // Then the call is refused with "PW_Error_Rate_Limited" and status 429
            // And no Team Day Request is created
        }
    );

    test.fixme('Team day requests for staff @card:GRP-002', { tag: '@api' }, async () => {
        // Tags: @card:GRP-002 @api @op:Groups.listTeamDayRequests
        // Given a coordinator
        // And three Team Day Requests: "Acme Logistics" with Status "New", "Harbor Credit Union" with Status "Scheduled", and "Lincoln Bank" with Status "Declined"
        // When the coordinator lists team day requests with statuses "New" and "Scheduled"
        // Then the answer lists "Acme Logistics" with status "New" and "Harbor Credit Union" with status "Scheduled"
        // And "Lincoln Bank" is not in the answer
        // And each row has companyName, contactName, contactEmail, headcount, earliestDate, latestDate, interests, status, and closedDays
    });

    test.fixme(
        'A user with no Portwood permission set sees no team day requests @card:GRP-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:GRP-002 @api @op:Groups.listTeamDayRequests @negative @security
            // Given a user with none of the Admin, Coordinator, or ChapterCoordinator permission set groups
            // And a Team Day Request "Acme Logistics" with Status "New"
            // When that user lists team day requests with status "New"
            // Then the call is refused with "PW_Error_Not_Authorized" before the service runs
            // And the Team Day Request is unchanged
        }
    );

    test.fixme('List 200 team day requests in one call @card:GRP-002', { tag: '@api' }, async () => {
        // Tags: @card:GRP-002 @api @op:Groups.listTeamDayRequests @bulk
        // Given a coordinator
        // And 200 Team Day Requests with Status "New" made by the factory
        // When the coordinator lists team day requests with status "New"
        // Then the answer lists 200 requests
        // And the call stays within 2 SOQL queries, 0 DML statements, and 500 ms of CPU
    });

    test.fixme(
        'Turn a team day request into an event with a reserved block of spots @card:GRP-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:GRP-002 @api @op:Groups.convertTeamDay
            // Given a coordinator
            // And a Program "Food Bank" that is Active, with a Role "Sorter"
            // And a Team Day Request from "Acme Logistics" for 12 people with Status "New"
            // When the coordinator turns the request into an event "Acme Team Day" in "Food Bank" for the role "Sorter", 30 days from today from 9:00 to 12:00, with 12 reserved spots
            //   """
            //   request = { requestId: <request>, eventName: "Acme Team Day", programId: <Food Bank>, roleId: <Sorter>,
            //               startsAt: <today+30 09:00>, endsAt: <today+30 12:00>, reservedSpots: 12 }
            //   Event = PW_Event__c (PW_Program__c, PW_Start__c, PW_End__c, PW_Reserved_Spots__c, PW_Team_Day_Request__c)
            //   """
            // Then an Event "Acme Team Day" exists in "Food Bank" with that Start and End, Reserved Spots 12, and Team Day Request set to the request
            // And the request has Status "Scheduled", Event "Acme Team Day", and Company set to an Account "Acme Logistics" with Corporate Partner checked
            // And a Volunteer Group "Acme Logistics" of Group Type "Company Team" exists with Account "Acme Logistics"
            // And a Shift for the event exists with People Needed 12, made through ShiftGeneration.createShift
            // And the answer has status "Scheduled" and eventId set to the new Event
        }
    );

    test.fixme(
        'Convert team day is refused for a request that was removed @card:GRP-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:GRP-002 @api @op:Groups.convertTeamDay @negative
            // Given a coordinator
            // And a Team Day Request from "Acme Logistics" that was deleted
            // When the coordinator turns that request into an event "Acme Team Day"
            // Then the call is refused with "PW_Error_Not_Found"
            // And no Event is created
        }
    );

    test.fixme(
        'Convert team day is refused when the event ends before it starts @card:GRP-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:GRP-002 @api @op:Groups.convertTeamDay @negative
            // Given a coordinator
            // And a Team Day Request from "Acme Logistics" with Status "New"
            // When the coordinator turns it into an event that starts at 12:00 and ends at 9:00 on the same day
            // Then the call is refused with "PW_Error_Shf_Ends_Before_Start"
            // And the request still has Status "New"
            // And no Event is created
        }
    );

    test.fixme(
        'Convert team day is refused when the role is not in the program @card:GRP-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:GRP-002 @api @op:Groups.convertTeamDay @negative
            // Given a coordinator
            // And Programs "Food Bank" and "Youth Mentoring", and a Role "Tutor" in "Youth Mentoring"
            // And a Team Day Request from "Acme Logistics" with Status "New"
            // When the coordinator turns it into an event in "Food Bank" for the role "Tutor"
            // Then the call is refused with "PW_Error_Validation"
            // And no Event or Shift is created
        }
    );

    test.fixme('Hours by company and the matching amount each owes @card:GRP-002', { tag: '@api' }, async () => {
        // Tags: @card:GRP-002 @api @op:Groups.getPartnerReport
        // Given a coordinator
        // And an Account "Acme Logistics" with Corporate Partner checked and Match per Hour 10.00
        // And three volunteers whose Account is "Acme Logistics", with Approved Time Entries this month of 4, 6, and 10 hours
        // And one more of their Time Entries this month of 5 hours with Status "Pending"
        // And an Account "Harbor Credit Union" with Corporate Partner checked, Match per Hour 5.00, and one volunteer with an Approved Time Entry of 8 hours this month
        // When the coordinator runs the partner report for this month
        // Then the "Acme Logistics" row has volunteers 3, hours 20, matchingRate 10.00, and matchingAmount 200.00
        // And the "Harbor Credit Union" row has volunteers 1, hours 8, matchingRate 5.00, and matchingAmount 40.00
        // And the pending 5 hours are not counted
    });

    test.fixme('The matching amount stops at the yearly match limit @card:GRP-002', { tag: '@api' }, async () => {
        // Tags: @card:GRP-002 @api @op:Groups.getPartnerReport
        // Given a coordinator
        // And an Account "Acme Logistics" with Corporate Partner checked, Match per Hour 10.00, and Yearly Match Limit 150.00
        // And its volunteers have 20 Approved hours this year
        // When the coordinator runs the partner report for this year
        // Then the "Acme Logistics" row has hours 20 and matchingAmount 150.00
    });
});
