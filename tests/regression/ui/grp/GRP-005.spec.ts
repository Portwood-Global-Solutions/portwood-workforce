// Regression script for GRP-005 (UI, through the screens): Plan a company team day.
// Skeleton written by tools/generators/regression from the @card:GRP-005 scenarios in
// score/acceptance/grp.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('GRP-005 Plan a company team day', () => {
    test.fixme('A coordinator turns a request into a shift for 12 people @card:GRP-005', { tag: '@ui' }, async () => {
        // Tags: @card:GRP-005 @api @ui @op:Groups.listTeamDayRequests @op:Groups.convertTeamDay
        // Given a coordinator in the Console
        // And a Program "Food Bank" that is Active
        // And a Team Day Request from "Acme Logistics" for 12 people with Status "New"
        // When the coordinator opens Groups, clicks Team days, clicks the Acme request, picks 9:00 to 12:00 on 30 days from today in "Food Bank", and clicks Make shift
        // Then the request shows Status "Scheduled"
        // And an Event for Acme exists with Reserved Spots 12
        // And a Shift for that event with People Needed 12 exists
        // And the screen links to the new event
    });

    test.fixme('A request for a closed date is flagged @card:GRP-005', { tag: '@ui' }, async () => {
        // Tags: @card:GRP-005 @api @ui @op:Groups.listTeamDayRequests
        // Given a coordinator in the Console
        // And a Closed Date 30 days from today for all locations, Reason "Holiday"
        // And a Team Day Request from "Acme Logistics" whose dates run from 30 to 37 days from today
        // When the coordinator opens the Team days list
        // Then listTeamDayRequests gives the Acme request closedDays with 30 days from today and reason "Holiday"
        // And the Acme request shows a flag that 30 days from today is a closed date ("Holiday")
        // And the flag uses words and an icon, not color alone
    });

    test.fixme('The partner report shows hours by the team @card:GRP-005', { tag: '@ui' }, async () => {
        // Tags: @card:GRP-005 @api @ui @op:Groups.getPartnerReport
        // Given a coordinator in the Console
        // And an Account "Acme Logistics" with Corporate Partner checked and Match per Hour 10.00
        // And its three volunteers have 20 Approved hours this month
        // When the coordinator opens Team days and clicks Partner report for this month
        // Then the report shows "Acme Logistics" with 3 volunteers, 20 hours, and a matching amount of 200.00
    });

    test.fixme('The team day screen explains a request that is gone @card:GRP-005', { tag: '@ui' }, async () => {
        // Tags: @card:GRP-005 @api @ui @op:Groups.convertTeamDay @negative
        // Given a coordinator in the Console on the Team days list
        // And the Acme request was deleted after the list loaded
        // When the coordinator clicks Make shift for it
        // Then the step shows the message for "PW_Error_Not_Found" in plain words
        // And no Event is created
    });

    test.fixme('The team day screen works by keyboard alone @card:GRP-005', { tag: '@ui' }, async () => {
        // Tags: @card:GRP-005 @ui @a11y
        // Given a coordinator in the Console with 200 Team Day Requests made by the factory
        // When the coordinator turns one request into a shift using only the keyboard
        // Then every control is reached with Tab and shows a visible focus ring
        // And the list of 200 requests is paged and sortable
        // And axe finds no WCAG 2.1 AA violations
    });
});
