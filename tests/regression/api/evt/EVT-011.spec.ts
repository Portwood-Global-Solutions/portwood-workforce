// Regression script for EVT-011 (API, through the Apex REST resources): Event registration service: hold a paid seat from the waitlist.
// Skeleton written by tools/generators/regression from the @card:EVT-011 scenarios in
// score/acceptance/evt.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('EVT-011 Event registration service: hold a paid seat from the waitlist', () => {
    test.fixme('A paid seat from the waitlist is held until it is paid @card:EVT-011', { tag: '@api' }, async () => {
        // Tags: @card:EVT-011 @api @op:EventRegistration.promoteEventWaitlists @system
        // Given a Published Event "Spring Fun Run" with Ticket Type "Supporter" at price 25.00, Capacity 2, and Waitlist checked
        // And the payments slot is set up and Portwood Settings has Paid Seat Hold Hours 48
        // And Cara is first on the waitlist for "Supporter"
        // When a "Supporter" seat is cancelled and the system runs promoteEventWaitlists
        // Then Cara's Registration has Status "Registered", Payment Status "Pending", Amount Due 25.00, and Hold Expires 48 hours from now
        //   """
        //   Registration = PW_Registration__c (PW_Status__c, PW_Payment_Status__c, PW_Amount_Due__c, PW_Hold_Expires__c)
        //   """
        // And a checkout request is saved for Cara's Registration (a Pending Payment with a Request ID), for the flow to send (PRV-013)
        // And a PW_Event_Seat_Held email is queued for Cara with the deadline, and no PW_Event_Ticket yet
    });

    test.fixme('An unpaid held seat goes to the next person @card:EVT-011', { tag: '@api' }, async () => {
        // Tags: @card:EVT-011 @api @op:EventRegistration.promoteEventWaitlists @system @negative
        // Given Cara's held "Supporter" seat has Hold Expires 1 hour ago and Payment Status "Pending"
        // And Dev is next on the waitlist
        // When PW_EventHoldJob runs
        // Then Cara's Registration has Status "Cancelled" and Payment Status "Expired", and a PW_Event_Hold_Expired email is queued for her
        // And Dev's Registration is now held for payment, with a PW_Event_Seat_Held email
    });

    test.fixme(
        'A cancelled seat goes to the next person through a queued run @card:EVT-011',
        { tag: '@api' },
        async () => {
            // Tags: @card:EVT-011 @api @op:EventRegistration.cancelMyRegistration @guest
            // Given a Published Event "Spring Fun Run" 21 days from today with Capacity 2 and Waitlist checked
            // And Ana and Ben each have a Registration with Status "Registered"
            // And Cara has a Registration with Status "Waitlisted" and Waitlist Position 1
            // And a volunteer "Ana Ruiz" is signed in to the portal
            // When Ana cancels her Registration
            // Then the answer has status "Cancelled" and one PW_EventWaitlistQueue job is queued for "Spring Fun Run"
            // And once it runs, Cara's Registration has Status "Registered", a QR Code, and no Waitlist Position, and a PW_Event_Ticket email is queued for her
        }
    );

    test.fixme(
        'The hourly hold job fills a free spot someone is waiting for @card:EVT-011',
        { tag: '@api' },
        async () => {
            // Tags: @card:EVT-011 @api @op:EventRegistration.promoteEventWaitlists @system
            // Given a Published Event "Book Swap" with Capacity 5, 4 Registered seats, no held seats, and Eli waitlisted at position 1
            // When PW_EventHoldJob runs
            // Then Eli's Registration has Status "Registered" and no Waitlist Position, and a PW_Event_Ticket email is queued for Eli
        }
    );
});
