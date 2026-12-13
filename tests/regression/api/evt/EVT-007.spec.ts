// Regression script for EVT-007 (API, through the Apex REST resources): Report on event registrations.
// Skeleton written by tools/generators/regression from the @card:EVT-007 scenarios in
// score/acceptance/evt.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('EVT-007 Report on event registrations', () => {
    test.fixme('Registrations by event match the event page @card:EVT-007', { tag: '@api' }, async () => {
        // Tags: @card:EVT-007 @api @ui
        // Given a Published Event "Spring Fun Run" with 12 Registrations with Status "Registered", 3 "Waitlisted", 2 "Attended", and 4 "Cancelled"
        // And a coordinator
        // When the coordinator opens the PW_Registrations_By_Event report (Registrations by Event) in the Portwood Events folder
        // Then the "Spring Fun Run" row shows 14 registered, 3 waitlisted, and 4 cancelled
        // And those numbers match the EventView counts for the event in listEvents
        // And the Portwood Events dashboard (PW_Event_Dashboard) shows the same numbers as the report
    });

    test.fixme('Attendance rate shows per event @card:EVT-007', { tag: '@api' }, async () => {
        // Tags: @card:EVT-007 @api @ui
        // Given a completed Event "Spring Fun Run" with 10 Registrations: 8 "Attended" and 2 "No Show"
        // And a completed Event "Book Swap" with 4 Registrations: 1 "Attended", 1 "No Show", and 2 Walk-Up Registrations "Attended"
        // And a coordinator
        // When the coordinator opens the PW_Attendance_By_Event report (Attendance by Event)
        // Then "Spring Fun Run" shows an attendance rate of 80%
        // And "Book Swap" shows an attendance rate of 75% and 2 walk-ups
    });

    test.fixme('Paid registrations show their payment status @card:EVT-007', { tag: '@api' }, async () => {
        // Tags: @card:EVT-007 @api @ui
        // Given a Published Event "Spring Fun Run" with paid Registrations whose Payment Status is "Paid" (3), "Pending" (2), "Failed" (1), and "Refunded" (1), and 5 free Registrations with Payment Status "Not Needed"
        //   """
        //   Registration = PW_Registration__c (PW_Payment_Status__c, PW_Amount_Due__c)
        //   Payment = PW_Payment__c (PW_Registration__c, PW_Status__c, PW_Amount__c)
        //   """
        // And a coordinator
        // When the coordinator opens the PW_Event_Payments report (Event Payments) for the event
        // Then the report groups the 7 paid Registrations by Payment Status with those counts
        // And the free Registrations are not counted as paid
    });

    test.fixme(
        'A user with no Portwood permission set cannot open the event reports @card:EVT-007',
        { tag: '@api' },
        async () => {
            // Tags: @card:EVT-007 @api @ui @negative @security
            // Given a user with no Portwood permission set
            // When that user opens the Portwood Events report folder and the Events dashboard folder
            // Then neither folder is shown to them
        }
    );

    test.fixme('Event reports run with 2,000 registrations @card:EVT-007', { tag: '@api' }, async () => {
        // Tags: @card:EVT-007 @api @bulk
        // Given 20 Published Events with 2,000 Registrations and Attendees between them from the sample data
        // And a coordinator
        // When the coordinator runs each report in the Portwood Events folder
        // Then every report finishes inside the standard report limits
        // And no report uses a field that a Portwood permission set hides
    });
});
