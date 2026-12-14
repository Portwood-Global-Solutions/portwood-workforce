// Regression script for ASG-005 (API, through the Apex REST resources): See and change your schedule.
// Skeleton written by tools/generators/regression from the @card:ASG-005 scenarios in
// score/acceptance/asg.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('ASG-005 See and change your schedule', () => {
    test.fixme('A volunteer cancels a shift and the spot opens @card:ASG-005', { tag: '@api' }, async () => {
        // Tags: @card:ASG-005 @api @ui @op:Assignment.listMySchedule @op:Assignment.cancelMyAssignment @guest
        // Given a full Shift "Saturday Food Sort" in 5 days with 2 People Needed
        // And a volunteer "Ana Ruiz" with a Confirmed Assignment on it, signed in to the portal
        // When Ana opens My Schedule, presses Cancel on "Saturday Food Sort", and confirms
        // Then the page no longer lists the shift as upcoming
        // And Ana's Assignment has Status "Cancelled"
        // And the shift shows 1 Open Spot
    });

    test.fixme('A volunteer adds their schedule to their phone calendar @card:ASG-005', { tag: '@api' }, async () => {
        // Tags: @card:ASG-005 @api @ui @op:Messaging.getMyCalendarFeed @guest
        // Given a volunteer "Ana Ruiz" with two Confirmed Assignments, signed in to the portal
        // When Ana opens My Schedule and presses Add to my calendar
        // Then the page shows her private calendar link to copy or open
        // And Ana's Contact now has a Calendar Feed Digest
        //   """
        //   Calendar Feed Digest = Contact.PW_Calendar_Feed_Digest__c (SHA-256 hex, never the link key itself)
        //   """
    });

    test.fixme('A to-do shows a waiver to sign @card:ASG-005', { tag: '@api' }, async () => {
        // Tags: @card:ASG-005 @api @ui @op:Eligibility.getMyComplianceSummary @guest
        // Given a volunteer "Ana Ruiz" whose Waiver Signature for "General Waiver 2026" Expired yesterday, signed in to the portal
        // And Ana has a Confirmed Assignment in 5 days whose Role needs that waiver series
        // When Ana opens My Schedule
        // Then a to-do says to sign the waiver, with a link to sign it
        // And the shift shows that something is missing before she can serve
    });

    test.fixme('A volunteer replaces or turns off their calendar link @card:ASG-005', { tag: '@api' }, async () => {
        // Given a volunteer "Ana Ruiz" with a calendar link, signed in to the portal
        // When Ana opens My Schedule, presses Get a new link, and confirms that the old link will stop working
        // Then the page shows the new link once, and the old link answers 404
        // When Ana presses Turn off and confirms
        // Then the page says her calendar link is off and shows Add to my calendar
        // And the new link answers 404
    });
});
