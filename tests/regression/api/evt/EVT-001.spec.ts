// Regression script for EVT-001 (API, through the Apex REST resources): Event registration service: setup.
// Skeleton written by tools/generators/regression from the @card:EVT-001 scenarios in
// score/acceptance/evt.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('EVT-001 Event registration service: setup', () => {
    test.fixme(
        "Save the New event wizard's answers with sessions and ticket types @card:EVT-001",
        { tag: '@api' },
        async () => {
            // Tags: @card:EVT-001 @api @op:EventRegistration.saveEventDraft
            // Given a Program "Community Meals" and a Location "Riverside Hall"
            // And a coordinator
            // And an event draft with no eventId:
            //   | answer             | value                          |
            //   | name               | Spring Fun Run                 |
            //   | eventType          | Attendee                       |
            //   | startsAt           | 21 days from today at 09:00    |
            //   | endsAt             | 21 days from today at 13:00    |
            //   | locationId         | Riverside Hall                 |
            //   | capacity           | 150                            |
            //   | registrationCloses | 20 days from today at 17:00    |
            // And the draft has two sessions, "5K Run" from 09:00 to 10:30 with capacity 100 and "Kids Dash" from 11:00 to 11:30 with capacity 40
            // And the draft has two ticket types, "Adult" at price 0 and "Supporter" at price 25.00 with capacity 50
            //   """
            //   Event = PW_Event__c (PW_Program__c, PW_Event_Type__c, PW_Start__c, PW_End__c, PW_Location__c, PW_Capacity__c, PW_Registration_Closes__c)
            //   Event Session = PW_Event_Session__c (PW_Event__c, PW_Start__c, PW_End__c, PW_Capacity__c)
            //   Ticket Type = PW_Ticket_Type__c (PW_Event__c, PW_Price__c, PW_Capacity__c)
            //   """
            // When the coordinator saves the draft
            // Then an Event "Spring Fun Run" exists under Program "Community Meals" with Status "Draft", Type "Attendee", and Capacity 150
            // And the Event has 2 Event Sessions and 2 Ticket Types with the prices and capacities given
            // And the answer is an EventView with status "Draft", registered 0, waitlisted 0, checkedIn 0, and no publicUrl
            // And saving the same draft again with the returned eventId updates the Event and creates no second Event
            // And the call stays within 5 SOQL queries and 3 DML statements
        }
    );

    test.fixme(
        'Save event draft is refused when the event ends before it starts @card:EVT-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:EVT-001 @api @op:EventRegistration.saveEventDraft @negative
            // Given a Program "Community Meals"
            // And a coordinator
            // And an event draft "Spring Fun Run" that starts 21 days from today at 13:00 and ends the same day at 09:00
            // When the coordinator saves the draft
            // Then the call is refused with "PW_Error_Shf_Ends_Before_Start"
            // And no Event, Event Session, or Ticket Type is created
        }
    );

    test.fixme(
        'Save event draft is refused when a session ends before it starts @card:EVT-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:EVT-001 @api @op:EventRegistration.saveEventDraft @negative
            // Given a Program "Community Meals"
            // And a coordinator
            // And an event draft "Spring Fun Run" whose session "5K Run" starts at 10:30 and ends at 09:00 on the event day
            // When the coordinator saves the draft
            // Then the call is refused with "PW_Error_Shf_Ends_Before_Start"
            // And no Event is created
        }
    );

    test.fixme(
        'Save event draft is refused when a required answer is missing @card:EVT-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:EVT-001 @api @op:EventRegistration.saveEventDraft @negative
            // Given a Program "Community Meals"
            // And a coordinator
            // And an event draft with a blank name and a ticket type with a negative price of -5.00
            // When the coordinator saves the draft
            // Then the call is refused with "PW_Error_Validation"
            // And no Event is created
        }
    );

    test.fixme(
        'Save event draft runs in user mode for a user with no Portwood permission set @card:EVT-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:EVT-001 @api @op:EventRegistration.saveEventDraft @negative @security
            // Given a Program "Community Meals"
            // And a user with none of the Coordinator, EventStaff, or ChapterCoordinator permission set groups
            // And a valid event draft "Spring Fun Run" with one free ticket type
            // When that user saves the draft
            // Then the call is refused with "PW_Error_Not_Authorized" before the service runs
            // And no Event, Event Session, or Ticket Type is created
            // And listing events as that user is refused the same way
        }
    );

    test.fixme('Publish an event and its public page @card:EVT-001', { tag: '@api' }, async () => {
        // Tags: @card:EVT-001 @api @op:EventRegistration.publishEvent
        // Given a Draft Event "Spring Fun Run" 21 days from today with one active Ticket Type "Adult" at price 0
        // And the Event has Show on Portal checked and Who Can See It "Public"
        // And a Campaign "Spring Fun Run 2027" linked to the Event
        //   """
        //   Event = PW_Event__c (PW_Status__c = Draft, PW_Show_On_Portal__c = true, PW_Visibility__c = Public, PW_Campaign__c)
        //   """
        // And a coordinator
        // When the coordinator publishes the event
        // Then the Event has Status "Published"
        // And the Campaign "Spring Fun Run 2027" is Active, with Campaign Member Statuses Registered, Waitlisted, Attended (responded), No Show, and Cancelled
        // And the answer is an EventView with status "Published" and a publicUrl ending in "#/events/" followed by the Event Id
        // And a guest with no session can open the event with getPublicEvent
        // And the call stays within 5 SOQL queries and 3 DML statements
    });

    test.fixme(
        'Publish event is refused: Add at least one ticket type before you publish @card:EVT-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:EVT-001 @api @op:EventRegistration.publishEvent @negative
            // Given a Draft Event "Spring Fun Run" 21 days from today with no Ticket Types
            // And a coordinator
            // When the coordinator publishes the event
            // Then the call is refused with "PW_Error_Evt_No_Tickets"
            // And the Event still has Status "Draft"
            // And getPublicEvent for the Event is refused with "PW_Error_Evt_Not_Published"
        }
    );

    test.fixme(
        'Publish event with a paid ticket is refused while the payments slot is not ready @card:EVT-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:EVT-001 @api @op:EventRegistration.publishEvent @op:ProviderSlots.getSlotStatuses @negative
            // Given a Draft Event "Spring Fun Run" 21 days from today with a Ticket Type "Supporter" at price 25.00
            // And the payments provider slot is not ready
            // And a coordinator
            // When the coordinator publishes the event
            // Then the call is refused with "PW_Error_Prv_Slot_Not_Ready"
            // And the Event still has Status "Draft"
        }
    );

    test.fixme('Publish event is refused for an event that was removed @card:EVT-001', { tag: '@api' }, async () => {
        // Tags: @card:EVT-001 @api @op:EventRegistration.publishEvent @negative
        // Given a coordinator
        // And the Id of an Event that was deleted
        // When the coordinator publishes that event
        // Then the call is refused with "PW_Error_Not_Found"
    });

    test.fixme('Events for staff, with registration counts @card:EVT-001', { tag: '@api' }, async () => {
        // Tags: @card:EVT-001 @api @op:EventRegistration.listEvents
        // Given a Published Event "Spring Fun Run" 21 days from today at Location "Riverside Hall" with Capacity 150
        // And it has 3 Registrations with Status "Registered", 2 with Status "Waitlisted", 1 with Status "Attended", and 1 with Status "Cancelled"
        // And a Draft Event "Fall Gala" 60 days from today in the same Program
        // And a Published Event "Old Picnic" 400 days ago
        // And a coordinator
        // When the coordinator lists events for the next 90 days with statuses "Draft" and "Published"
        // Then the answer lists "Spring Fun Run" and "Fall Gala" and not "Old Picnic"
        // And "Spring Fun Run" shows registered 4, waitlisted 2, checkedIn 1, capacity 150, and locationName "Riverside Hall"
        // And the call stays within 3 SOQL queries
    });

    test.fixme(
        'List events is refused when the date range ends before it starts @card:EVT-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:EVT-001 @api @op:EventRegistration.listEvents @negative
            // Given a coordinator
            // When the coordinator lists events from 30 days from today to 10 days from today
            // Then the call is refused with "PW_Error_Validation"
        }
    );

    test.fixme(
        'Mirror registrations to Campaign Members when the event has a Campaign @card:EVT-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:EVT-001 @api @op:EventRegistration.syncCampaignMembers @system
            // Given a Published Event "Spring Fun Run" linked to a Campaign "Spring Fun Run 2027"
            // And Registrations for "Ana Ruiz" with Status "Registered", "Ben Cole" with Status "Attended", and "Cara Diaz" with Status "Cancelled"
            // And a Published Event "Book Swap" with no Campaign and a Registration for "Dev Shah"
            //   """
            //   Registration = PW_Registration__c (PW_Event__c, PW_Registrant__c, PW_Status__c)
            //   Campaign Member = CampaignMember (CampaignId, ContactId, Status)
            //   """
            // When the system syncs Campaign Members for all four Registrations
            // Then Ana, Ben, and Cara each have one Campaign Member on "Spring Fun Run 2027" with Status "Registered", "Attended", and "Cancelled"
            // And the Campaign has the Campaign Member Statuses Registered, Waitlisted, Attended (responded), No Show, and Cancelled, set when the event was published
            // And Dev has no Campaign Member
            // And the answer is 3
            // And running the sync again creates no duplicate Campaign Members and answers 3
        }
    );

    test.fixme('Mirror 200 registrations to Campaign Members in one call @card:EVT-001', { tag: '@api' }, async () => {
        // Tags: @card:EVT-001 @api @op:EventRegistration.syncCampaignMembers @system @bulk
        // Given a Published Event "Spring Fun Run" linked to a Campaign "Spring Fun Run 2027"
        // And 200 Registrations on the Event, each for a different Contact, with Status "Registered"
        // When the system syncs Campaign Members for the 200 Registrations
        // Then the Campaign has 200 Campaign Members
        // And the answer is 200
        // And the call stays within 3 SOQL queries, 2 DML statements, and 1500 ms of CPU
    });

    test.fixme(
        'Sync campaign members is refused for more than 200 registrations @card:EVT-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:EVT-001 @api @op:EventRegistration.syncCampaignMembers @system @negative
            // Given a Published Event "Spring Fun Run" linked to a Campaign with 201 Registrations
            // When the system syncs Campaign Members for all 201 Registrations in one call
            // Then the call is refused with "PW_Error_Too_Many"
            // And no Campaign Member is created
        }
    );
});
