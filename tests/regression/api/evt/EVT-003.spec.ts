// Regression script for EVT-003 (API, through the Apex REST resources): Event registration service: online.
// Skeleton written by tools/generators/regression from the @card:EVT-003 scenarios in
// score/acceptance/evt.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('EVT-003 Event registration service: online', () => {
    test.fixme(
        'Published events for the public Events page and the website embed @card:EVT-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:EVT-003 @api @op:EventRegistration.listPublicEvents @public
            // Given a Published Event "Spring Fun Run" 21 days from today with Show on Portal checked and Who Can See It "Public"
            // And a Draft Event "Fall Gala" 60 days from today
            // And a Published Event "Board Dinner" with Who Can See It "Invite Only"
            // And a Published Event "Old Picnic" that ended 10 days ago
            // And no session
            // When anyone lists public events for the next 90 days
            // Then the answer lists "Spring Fun Run" only
            // And each event carries only the PublicEventView fields: eventId, name, descriptionHtml, startsAt, endsAt, locationName, virtualEvent, spotsLeft, ticketTypes, sessions, shareUrl
            // And no answer holds a Registration, Contact, Campaign, or Reserved Spots value
            // And the call stays within 4 SOQL queries and 2000 rows
        }
    );

    test.fixme(
        'List public events is refused when the search text is too long @card:EVT-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:EVT-003 @api @op:EventRegistration.listPublicEvents @public @negative
            // Given no session
            // When anyone lists public events with search text 81 characters long
            // Then the call is refused with "PW_Error_Validation" and status 400
        }
    );

    test.fixme('One published event page @card:EVT-003', { tag: '@api' }, async () => {
        // Tags: @card:EVT-003 @api @op:EventRegistration.getPublicEvent @public
        // Given a Published Event "Spring Fun Run" 21 days from today with Capacity 150 and 140 Registered seats
        // And Ticket Types "Adult" at price 0 and "Supporter" at price 25.00 with Capacity 50 and 50 sold
        // And an inactive Ticket Type "Staff Comp"
        // And a session "5K Run" with Capacity 100
        // And no session
        // When anyone opens the event page
        // Then the answer has name "Spring Fun Run", spotsLeft 10, and a shareUrl
        // And ticketTypes list "Adult" and "Supporter" with "Supporter" showing spotsLeft 0, and not "Staff Comp"
        // And sessions list "5K Run" with its spotsLeft
        // And the answer has only allow-listed fields
        // And the call stays within 4 SOQL queries
    });

    test.fixme(
        'Get public event is refused: This event is not published yet @card:EVT-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:EVT-003 @api @op:EventRegistration.getPublicEvent @public @negative
            // Given a Draft Event "Fall Gala" 60 days from today
            // And no session
            // When anyone opens the event page for "Fall Gala"
            // Then the call is refused with "PW_Error_Evt_Not_Published" and status 400
            // And the answer holds no field of the Event
        }
    );

    test.fixme(
        'Book an event with only an email address; the ticket arrives by email, and the answer is the same for known and unknown emails @card:EVT-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:EVT-003 @api @op:EventRegistration.registerPublic @public
            // Given a Published Event "Spring Fun Run" 21 days from today with Ticket Type "Adult" at price 0
            // And a Contact "Ana Ruiz" with email "ana.ruiz@example.org"
            // And no Contact with email "new.person@example.org"
            // And no session
            // When anyone books one "Adult" ticket with email "ana.ruiz@example.org", and then with email "new.person@example.org", first name "Noa", last name "Park"
            // Then both answers are identical: accepted true and the same messageKey
            // And both calls take about the same time
            // And Ana has a Registration on the Event with Source "Portal", Status "Registered", and a QR Code
            // And a new Contact "Noa Park" with email "new.person@example.org" has a Registration on the Event
            // And a PW_Event_Ticket email with the QR Code is queued for each of them
            // And no answer holds a Registration Id, Contact Id, or ticket code
        }
    );

    test.fixme('Book a paid ticket with only an email address @card:EVT-003', { tag: '@api' }, async () => {
        // Tags: @card:EVT-003 @api @op:EventRegistration.registerPublic @public
        // Given a Published Event "Spring Fun Run" 21 days from today with Ticket Type "Supporter" at price 25.00
        // And the payments slot is set up
        // And no session
        // When anyone books one "Supporter" ticket with email "noa.park@example.org", first name "Noa", last name "Park"
        // Then the answer has accepted true
        // And Noa's Registration has Amount Due 25.00 and Payment Status "Pending"
        // And a PW_Provider_Request__e event is published for the Registration
    });

    test.fixme(
        'Register public is refused: Sign-ups for this event are closed @card:EVT-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:EVT-003 @api @op:EventRegistration.registerPublic @public @negative
            // Given a Published Event "Spring Fun Run" whose Registration Closes was yesterday
            // And no session
            // When anyone books one ticket with email "noa.park@example.org"
            // Then the call is refused with "PW_Error_Evt_Registration_Closed" and status 400
            // And no Contact, Registration, or Message is created
        }
    );

    test.fixme(
        'Register public is refused when someone in the party is too young @card:EVT-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:EVT-003 @api @op:EventRegistration.registerPublic @public @negative
            // Given a Published Event "Spring Fun Run" with Ticket Type "Adult" with Minimum Age 18
            // And no session
            // When anyone books two "Adult" tickets with email "noa.park@example.org", one attendee marked as a minor
            // Then the call is refused with "PW_Error_Evt_Too_Young"
            // And no Registration is created
        }
    );

    test.fixme(
        'Register public is refused after too many tries from one email and address @card:EVT-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:EVT-003 @api @op:EventRegistration.registerPublic @public @negative @security
            // Given a Published Event "Spring Fun Run" with Ticket Type "Adult" at price 0
            // And no session
            // And Portwood Settings has Public Forms per Hour (One Address) 30, the default
            // And the Rate Limit Bucket for email "noa.park@example.org" already holds 30 tries this hour
            // When anyone books one more ticket with email "noa.park@example.org"
            // Then the call is refused with "PW_Error_Rate_Limited" and status 429
            // And no Registration or Message is created
        }
    );

    test.fixme(
        'Register public is refused when the email is missing or not an email @card:EVT-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:EVT-003 @api @op:EventRegistration.registerPublic @public @negative
            // Given a Published Event "Spring Fun Run" with Ticket Type "Adult" at price 0
            // And no session
            // When anyone books one ticket with email "not-an-email"
            // Then the call is refused with "PW_Error_Validation" and status 400
            // And no Contact or Registration is created
        }
    );

    test.fixme(
        'The signed-in volunteer books an event for themselves and their party @card:EVT-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:EVT-003 @api @op:EventRegistration.registerMe @guest
            // Given a Published Event "Spring Fun Run" 21 days from today with Ticket Types "Adult" at price 0 and "Child" at price 0
            // And the Event has a session "Kids Dash" with Capacity 40
            // And a volunteer "Ana Ruiz" is signed in to the portal
            // When Ana books one "Adult" ticket for herself and one "Child" ticket for "Leo Ruiz", a minor, in session "Kids Dash"
            // Then a Registration on the Event has Registrant Ana, Source "Portal", Status "Registered", Party Size 2, and a QR Code
            // And it has an Attendee for Ana and an Attendee with Guest Name "Leo Ruiz" whose Session Choices include "Kids Dash"
            // And the answer has status "Registered", the ticketCode, and paymentRequired false
            // And a PW_Event_Ticket email is queued for Ana
            // And the call stays within 9 SOQL queries and 5 DML statements
        }
    );

    test.fixme(
        'The signed-in volunteer joins the waitlist of a full event @card:EVT-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:EVT-003 @api @op:EventRegistration.registerMe @guest
            // Given a Published Event "Spring Fun Run" with Capacity 2, Waitlist checked, and 2 Registered seats
            // And Portwood Settings has Waitlists On checked
            // And a volunteer "Ana Ruiz" is signed in to the portal
            // When Ana books one "Adult" ticket for herself with joinWaitlist true
            // Then Ana's Registration has Status "Waitlisted" and Waitlist Position 1
            // And the answer has status "Waitlisted" and no ticketCode
            // And a PW_Event_Waitlist_Joined email is queued for Ana
        }
    );

    test.fixme(
        'Register me on a full event answers sold out when the person did not ask for the waitlist @card:EVT-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:EVT-003 @api @op:EventRegistration.registerMe @guest @negative
            // Given a Published Event "Spring Fun Run" with Capacity 2, Waitlist checked, and 2 Registered seats
            // And a volunteer "Ana Ruiz" is signed in to the portal
            // When Ana books one "Adult" ticket for herself with joinWaitlist false
            // Then the call is refused with "PW_Error_Evt_Sold_Out" and status 400
            // And no Registration is created for Ana
        }
    );

    test.fixme(
        'Register me is rate limited after too many bookings in an hour @card:EVT-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:EVT-003 @api @op:EventRegistration.registerMe @guest @negative @security
            // Given Portwood Settings has Event Sign-Ups per Hour 10, the default
            // And a volunteer "Ana Ruiz" is signed in to the portal and has made 10 bookings in the last hour
            // When Ana books one more ticket
            // Then the call is refused with "PW_Error_Rate_Limited" and status 429
            // And no Registration is created
        }
    );

    test.fixme('Register me with no attendees is refused @card:EVT-003', { tag: '@api' }, async () => {
        // Tags: @card:EVT-003 @api @op:EventRegistration.registerMe @guest @negative
        // Given a Published Event "Spring Fun Run"
        // And a volunteer "Ana Ruiz" is signed in to the portal
        // When Ana books with an empty attendee list
        // Then the call is refused with "PW_Error_Validation" and status 400
        // And no Registration is created
    });

    test.fixme(
        'Register me is refused when the ticket is sold out and the event has no waitlist @card:EVT-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:EVT-003 @api @op:EventRegistration.registerMe @guest @negative
            // Given a Published Event "Spring Fun Run" with Waitlist unchecked and Ticket Type "Adult" with Capacity 2 and 2 sold
            // And a volunteer "Ana Ruiz" is signed in to the portal
            // When Ana books one "Adult" ticket with joinWaitlist true
            // Then the call is refused with "PW_Error_Evt_Sold_Out" and status 400
            // And no Registration is created for Ana
        }
    );

    test.fixme('Register me is refused when a picked session is full @card:EVT-003', { tag: '@api' }, async () => {
        // Tags: @card:EVT-003 @api @op:EventRegistration.registerMe @guest @negative
        // Given a Published Event "Spring Fun Run" with a session "Kids Dash" with Capacity 1 that already has 1 Attendee
        // And a volunteer "Ana Ruiz" is signed in to the portal
        // When Ana books one "Adult" ticket in session "Kids Dash"
        // Then the call is refused with "PW_Error_Evt_Session_Full"
        // And no Registration is created for Ana
    });

    test.fixme(
        'Register me is refused when registration is closed or the party is too young @card:EVT-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:EVT-003 @api @op:EventRegistration.registerMe @guest @negative
            // Given a Published Event "Spring Fun Run" whose Registration Closes was yesterday
            // And a Published Event "Night Hike" with Ticket Type "Adult" with Minimum Age 18
            // And a volunteer "Ana Ruiz" is signed in to the portal
            // When Ana books "Spring Fun Run", and then "Night Hike" with a minor in her party
            // Then the first call is refused with "PW_Error_Evt_Registration_Closed" and the second with "PW_Error_Evt_Too_Young"
            // And no Registration is created for Ana
        }
    );

    test.fixme(
        'Register me is refused for an invite-only event the person was not invited to @card:EVT-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:EVT-003 @api @op:EventRegistration.registerMe @guest @negative @security
            // Given a Published Event "Board Dinner" with Who Can See It "Invite Only" and no Invite for Ana
            // And a volunteer "Ana Ruiz" is signed in to the portal
            // When Ana books one ticket on "Board Dinner"
            // Then the call is refused with "PW_Error_Not_Authorized"
            // And no Registration is created
        }
    );

    test.fixme(
        "The signed-in volunteer cancels a booking; the event's waitlist moves up @card:EVT-003",
        { tag: '@api' },
        async () => {
            // Tags: @card:EVT-003 @api @op:EventRegistration.cancelMyRegistration @guest
            // Given a Published Event "Spring Fun Run" 21 days from today with Capacity 2 and Waitlist checked
            // And Ana has a Registration with Status "Registered" and Party Size 1
            // And Ben has a Registration with Status "Registered"
            // And Cara has a Registration with Status "Waitlisted" and Waitlist Position 1
            // And Dev has a Registration with Status "Waitlisted" and Waitlist Position 2
            // And a volunteer "Ana Ruiz" is signed in to the portal
            // When Ana cancels her Registration
            // Then Ana's Registration has Status "Cancelled"
            // And the answer has status "Cancelled"
            // And once the queued waitlist run finishes, Cara's Registration has Status "Registered", a QR Code, and no Waitlist Position
            // And Dev's Registration has Waitlist Position 1
            // (A25: the cancel queues PW_EventWaitlistQueue; poll Cara's Registration until the run finishes)
            // And a PW_Registration_Cancelled email is queued for Ana and a PW_Event_Ticket email is queued for Cara
            // And the call stays within 5 SOQL queries and 3 DML statements
        }
    );

    test.fixme(
        "Cancel my registration is refused for another person's booking @card:EVT-003",
        { tag: '@api' },
        async () => {
            // Tags: @card:EVT-003 @api @op:EventRegistration.cancelMyRegistration @guest @negative @security
            // Given a Published Event "Spring Fun Run" with a Registration for "Ben Cole" with Status "Registered"
            // And a volunteer "Ana Ruiz" is signed in to the portal
            // When Ana cancels Ben's Registration by its Id
            // Then the call is refused with "PW_Error_Not_Authorized"
            // And Ben's Registration still has Status "Registered"
            // And no email is queued
        }
    );

    test.fixme(
        'Cancel my registration is refused for a booking that was removed @card:EVT-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:EVT-003 @api @op:EventRegistration.cancelMyRegistration @guest @negative
            // Given a volunteer "Ana Ruiz" is signed in to the portal
            // And the Id of Ana's Registration that was deleted
            // When Ana cancels that Registration
            // Then the call is refused with "PW_Error_Not_Found"
        }
    );

    test.fixme("The signed-in volunteer's tickets with QR codes @card:EVT-003", { tag: '@api' }, async () => {
        // Tags: @card:EVT-003 @api @op:EventRegistration.listMyTickets @guest
        // Given a volunteer "Ana Ruiz" with a Registration on "Spring Fun Run" at "Riverside Hall" with Party Size 2, QR Code "K7Q2M9XA", and Attendees "Ana Ruiz" and "Leo Ruiz"
        // And Ana has a Cancelled Registration on "Book Swap"
        // And a volunteer "Ben Cole" with a Registration on "Spring Fun Run"
        // And Ana is signed in to the portal
        // When Ana lists her tickets
        // Then the answer has a ticket for "Spring Fun Run" with ticketCode "K7Q2M9XA", partySize 2, locationName "Riverside Hall", status "Registered", and attendeeNames "Ana Ruiz" and "Leo Ruiz"
        // And the "Book Swap" ticket shows status "Cancelled"
        // And no ticket belongs to Ben
        // And the call stays within 3 SOQL queries
    });

    test.fixme(
        'EventRegistration online refuses a missing, expired, or forged session @card:EVT-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:EVT-003 @api @op:EventRegistration.registerMe @op:EventRegistration.cancelMyRegistration @op:EventRegistration.listMyTickets @guest @negative @security
            // Given a Published Event "Spring Fun Run" with Ticket Type "Adult" and a Registration for "Ana Ruiz"
            // And these sessions:
            //   | session                                  |
            //   | no session                               |
            //   | a blank session                          |
            //   | an expired session for Ana               |
            //   | a revoked session for Ana                |
            //   | a forged session                         |
            //   | a Kiosk session without the self scope   |
            // When each session calls registerMe, cancelMyRegistration, and listMyTickets
            // Then every call is refused with "PW_Error_Not_Authorized" and status 401
            // And no query runs before the refusal
            // And no Registration, Attendee, Payment, or Message is created or changed
        }
    );

    test.fixme('Fill freed spots on events from their waitlists @card:EVT-003', { tag: '@api' }, async () => {
        // Tags: @card:EVT-003 @api @op:EventRegistration.promoteEventWaitlists @system
        // Given a Published Event "Spring Fun Run" with Capacity 3, Waitlist checked, 2 Registered seats, and Registrations waitlisted for Cara (position 1) and Dev (position 2)
        // And a Published Event "Book Swap" with Capacity 5, 5 Registered seats, and a Registration waitlisted for Eli
        // When the system promotes waitlists for both events
        // Then Cara's Registration has Status "Registered" and a QR Code
        // And Dev's Registration has Status "Waitlisted" and Waitlist Position 1
        // And Eli's Registration is still "Waitlisted"
        // And a PW_Event_Ticket email is queued for Cara
        // And the answer is 1
    });

    test.fixme('Fill freed spots on 200 events in one call @card:EVT-003', { tag: '@api' }, async () => {
        // Tags: @card:EVT-003 @api @op:EventRegistration.promoteEventWaitlists @system @bulk
        // Given 200 Published Events, each with one free spot and one Registration waitlisted at position 1
        // When the system promotes waitlists for the 200 events
        // Then each of the 200 waitlisted Registrations has Status "Registered"
        // And the answer is 200
        // And the call stays within 5 SOQL queries, 2 DML statements, and 3000 ms of CPU
    });

    test.fixme(
        'Promote event waitlists is refused for more than 200 events @card:EVT-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:EVT-003 @api @op:EventRegistration.promoteEventWaitlists @system @negative
            // Given 201 Published Events
            // When the system promotes waitlists for all 201 events in one call
            // Then the call is refused with "PW_Error_Too_Many"
            // And no Registration changes
        }
    );
});
