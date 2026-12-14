@module:evt
Feature: Event registration
  Events with sessions and ticket types, public event pages, registration (free, or paid through the
  payments slot), party bookings, waitlists, QR tickets, door check-in, walk-ups, and Campaign Members.

  # ---------------------------------------------------------------------------
  # EVT-001 Setup: build, publish, and list events; keep Campaign Members in step
  # ---------------------------------------------------------------------------

  @card:EVT-001 @api @op:EventRegistration.saveEventDraft
  Scenario: Save the New event wizard's answers with sessions and ticket types
    Given a Program "Community Meals" and a Location "Riverside Hall"
    And a coordinator
    And an event draft with no eventId:
      | answer             | value                          |
      | name               | Spring Fun Run                 |
      | eventType          | Attendee                       |
      | startsAt           | 21 days from today at 09:00    |
      | endsAt             | 21 days from today at 13:00    |
      | locationId         | Riverside Hall                 |
      | capacity           | 150                            |
      | registrationCloses | 20 days from today at 17:00    |
    And the draft has two sessions, "5K Run" from 09:00 to 10:30 with capacity 100 and "Kids Dash" from 11:00 to 11:30 with capacity 40
    And the draft has two ticket types, "Adult" at price 0 and "Supporter" at price 25.00 with capacity 50
      """
      Event = PW_Event__c (PW_Program__c, PW_Event_Type__c, PW_Start__c, PW_End__c, PW_Location__c, PW_Capacity__c, PW_Registration_Closes__c)
      Event Session = PW_Event_Session__c (PW_Event__c, PW_Start__c, PW_End__c, PW_Capacity__c)
      Ticket Type = PW_Ticket_Type__c (PW_Event__c, PW_Price__c, PW_Capacity__c)
      """
    When the coordinator saves the draft
    Then an Event "Spring Fun Run" exists under Program "Community Meals" with Status "Draft", Type "Attendee", and Capacity 150
    And the Event has 2 Event Sessions and 2 Ticket Types with the prices and capacities given
    And the answer is an EventView with status "Draft", registered 0, waitlisted 0, checkedIn 0, and no publicUrl
    And saving the same draft again with the returned eventId updates the Event and creates no second Event
    And the call stays within 5 SOQL queries and 3 DML statements

  @card:EVT-001 @api @op:EventRegistration.saveEventDraft @negative
  Scenario: Save event draft is refused when the event ends before it starts
    Given a Program "Community Meals"
    And a coordinator
    And an event draft "Spring Fun Run" that starts 21 days from today at 13:00 and ends the same day at 09:00
    When the coordinator saves the draft
    Then the call is refused with "PW_Error_Shf_Ends_Before_Start"
    And no Event, Event Session, or Ticket Type is created

  @card:EVT-001 @api @op:EventRegistration.saveEventDraft @negative
  Scenario: Save event draft is refused when a session ends before it starts
    Given a Program "Community Meals"
    And a coordinator
    And an event draft "Spring Fun Run" whose session "5K Run" starts at 10:30 and ends at 09:00 on the event day
    When the coordinator saves the draft
    Then the call is refused with "PW_Error_Shf_Ends_Before_Start"
    And no Event is created

  @card:EVT-001 @api @op:EventRegistration.saveEventDraft @negative
  Scenario: Save event draft is refused when a required answer is missing
    Given a Program "Community Meals"
    And a coordinator
    And an event draft with a blank name and a ticket type with a negative price of -5.00
    When the coordinator saves the draft
    Then the call is refused with "PW_Error_Validation"
    And no Event is created

  @card:EVT-001 @api @op:EventRegistration.saveEventDraft @negative @security
  Scenario: Save event draft runs in user mode for a user with no Portwood permission set
    Given a Program "Community Meals"
    And a user with none of the Coordinator, EventStaff, or ChapterCoordinator permission set groups
    And a valid event draft "Spring Fun Run" with one free ticket type
    When that user saves the draft
    Then the call is refused with "PW_Error_Not_Authorized" before the service runs
    And no Event, Event Session, or Ticket Type is created
    And listing events as that user is refused the same way

  @card:EVT-001 @api @op:EventRegistration.publishEvent
  Scenario: Publish an event and its public page
    Given a Draft Event "Spring Fun Run" 21 days from today with one active Ticket Type "Adult" at price 0
    And the Event has Show on Portal checked and Who Can See It "Public"
    And a Campaign "Spring Fun Run 2027" linked to the Event
      """
      Event = PW_Event__c (PW_Status__c = Draft, PW_Show_On_Portal__c = true, PW_Visibility__c = Public, PW_Campaign__c)
      """
    And a coordinator
    When the coordinator publishes the event
    Then the Event has Status "Published"
    And the Campaign "Spring Fun Run 2027" is Active, with Campaign Member Statuses Registered, Waitlisted, Attended (responded), No Show, and Cancelled
    And the answer is an EventView with status "Published" and a publicUrl ending in "#/events/" followed by the Event Id
    And a guest with no session can open the event with getPublicEvent
    And the call stays within 5 SOQL queries and 3 DML statements

  @card:EVT-001 @api @op:EventRegistration.publishEvent @negative
  Scenario: Publish event is refused: Add at least one ticket type before you publish
    Given a Draft Event "Spring Fun Run" 21 days from today with no Ticket Types
    And a coordinator
    When the coordinator publishes the event
    Then the call is refused with "PW_Error_Evt_No_Tickets"
    And the Event still has Status "Draft"
    And getPublicEvent for the Event is refused with "PW_Error_Evt_Not_Published"

  @card:EVT-001 @api @op:EventRegistration.publishEvent @op:ProviderSlots.getSlotStatuses @negative
  Scenario: Publish event with a paid ticket is refused while the payments slot is not ready
    Given a Draft Event "Spring Fun Run" 21 days from today with a Ticket Type "Supporter" at price 25.00
    And the payments provider slot is not ready
    And a coordinator
    When the coordinator publishes the event
    Then the call is refused with "PW_Error_Prv_Slot_Not_Ready"
    And the Event still has Status "Draft"

  @card:EVT-001 @api @op:EventRegistration.publishEvent @negative
  Scenario: Publish event is refused for an event that was removed
    Given a coordinator
    And the Id of an Event that was deleted
    When the coordinator publishes that event
    Then the call is refused with "PW_Error_Not_Found"

  @card:EVT-001 @api @op:EventRegistration.listEvents
  Scenario: Events for staff, with registration counts
    Given a Published Event "Spring Fun Run" 21 days from today at Location "Riverside Hall" with Capacity 150
    And it has 3 Registrations with Status "Registered", 2 with Status "Waitlisted", 1 with Status "Attended", and 1 with Status "Cancelled"
    And a Draft Event "Fall Gala" 60 days from today in the same Program
    And a Published Event "Old Picnic" 400 days ago
    And a coordinator
    When the coordinator lists events for the next 90 days with statuses "Draft" and "Published"
    Then the answer lists "Spring Fun Run" and "Fall Gala" and not "Old Picnic"
    And "Spring Fun Run" shows registered 4, waitlisted 2, checkedIn 1, capacity 150, and locationName "Riverside Hall"
    And the call stays within 3 SOQL queries

  @card:EVT-001 @api @op:EventRegistration.listEvents @negative
  Scenario: List events is refused when the date range ends before it starts
    Given a coordinator
    When the coordinator lists events from 30 days from today to 10 days from today
    Then the call is refused with "PW_Error_Validation"

  @card:EVT-001 @api @op:EventRegistration.syncCampaignMembers @system
  Scenario: Mirror registrations to Campaign Members when the event has a Campaign
    Given a Published Event "Spring Fun Run" linked to a Campaign "Spring Fun Run 2027"
    And Registrations for "Ana Ruiz" with Status "Registered", "Ben Cole" with Status "Attended", and "Cara Diaz" with Status "Cancelled"
    And a Published Event "Book Swap" with no Campaign and a Registration for "Dev Shah"
      """
      Registration = PW_Registration__c (PW_Event__c, PW_Registrant__c, PW_Status__c)
      Campaign Member = CampaignMember (CampaignId, ContactId, Status)
      """
    When the system syncs Campaign Members for all four Registrations
    Then Ana, Ben, and Cara each have one Campaign Member on "Spring Fun Run 2027" with Status "Registered", "Attended", and "Cancelled"
    And the Campaign has the Campaign Member Statuses Registered, Waitlisted, Attended (responded), No Show, and Cancelled, set when the event was published
    And Dev has no Campaign Member
    And the answer is 3
    And running the sync again creates no duplicate Campaign Members and answers 3

  @card:EVT-001 @api @op:EventRegistration.syncCampaignMembers @system @bulk
  Scenario: Mirror 200 registrations to Campaign Members in one call
    Given a Published Event "Spring Fun Run" linked to a Campaign "Spring Fun Run 2027"
    And 200 Registrations on the Event, each for a different Contact, with Status "Registered"
    When the system syncs Campaign Members for the 200 Registrations
    Then the Campaign has 200 Campaign Members
    And the answer is 200
    And the call stays within 3 SOQL queries, 2 DML statements, and 1500 ms of CPU

  @card:EVT-001 @api @op:EventRegistration.syncCampaignMembers @system @negative
  Scenario: Sync campaign members is refused for more than 200 registrations
    Given a Published Event "Spring Fun Run" linked to a Campaign with 201 Registrations
    When the system syncs Campaign Members for all 201 Registrations in one call
    Then the call is refused with "PW_Error_Too_Many"
    And no Campaign Member is created

  # ---------------------------------------------------------------------------
  # EVT-002 Door: ticket scan and walk-ups
  # ---------------------------------------------------------------------------

  @card:EVT-002 @api @op:EventRegistration.scanTicket
  Scenario: Staff scan a QR ticket at the door (Event Check-in, Salesforce mobile app)
    Given a Published Event "Spring Fun Run" happening today
    And a Registration for "Ana Ruiz" with Status "Registered", Party Size 2, and QR Code "K7Q2M9XA"
    And the Registration has 2 Attendees, "Ana Ruiz" and "Leo Ruiz", not checked in
      """
      Registration = PW_Registration__c (PW_Check_In_Ref__c = K7Q2M9XA, PW_Party_Size__c = 2)
      Attendee = PW_Attendee__c (PW_Checked_In_At__c blank)
      """
    And a user with the EventStaff permission set group
    When the event staff member scans ticket code "K7Q2M9XA" for the event
    Then the answer has outcome "Admitted", messageKey "events.scan.admitted", partyName "Ana Ruiz", partySize 2, and the Registration's Id
    And the Registration has Status "Attended"
    And both Attendees have Checked In At set to now
    And the call stays within 3 SOQL queries and 2 DML statements

  @card:EVT-002 @api @op:EventRegistration.scanTicket
  Scenario: A ticket for another event or a cancelled ticket is not admitted
    Given Published Events "Spring Fun Run" and "Book Swap" happening today
    And a Registration on "Book Swap" with QR Code "BOOK0001" and Status "Registered"
    And a Registration on "Spring Fun Run" with QR Code "RUN00002" and Status "Cancelled"
    And a user with the EventStaff permission set group
    When the event staff member scans "BOOK0001", "RUN00002", and "NOPE9999" for "Spring Fun Run"
    Then the outcomes are "WrongEvent", "Cancelled", and "NotFound" in that order
    And their messageKeys are "events.scan.wrongEvent", "events.scan.cancelled", and "events.scan.notFound"
    And no Registration or Attendee changes

  @card:EVT-002 @api @op:EventRegistration.scanTicket @negative
  Scenario: Scan ticket is refused when the code is blank or too long
    Given a Published Event "Spring Fun Run" happening today
    And a user with the EventStaff permission set group
    When the event staff member scans a ticket code that is blank and then one 65 characters long
    Then both calls are refused with "PW_Error_Validation"

  @card:EVT-002 @api @op:EventRegistration.scanTicket @negative @security
  Scenario: Scan ticket runs in user mode for a user with no Portwood permission set
    Given a Published Event "Spring Fun Run" happening today with a Registration whose QR Code is "K7Q2M9XA"
    And a user with none of the Coordinator, EventStaff, or ChapterCoordinator permission set groups
    When that user scans "K7Q2M9XA" for the event
    Then the call is refused with "PW_Error_Not_Authorized" before the service runs
    And the Registration still has Status "Registered" and no Attendee is checked in

  @card:EVT-002 @api @op:EventRegistration.scanTicket @bulk
  Scenario: Scan a ticket on an event with 200 registrations
    Given a Published Event "Spring Fun Run" happening today
    And 200 Registrations on the Event, each with its own QR Code and one Attendee
    And a user with the EventStaff permission set group
    When the event staff member scans the QR Code of the 137th Registration
    Then the answer has outcome "Admitted" for that Registration
    And only that Registration changes to Status "Attended"
    And the call stays within 3 SOQL queries, 2 DML statements, and 500 ms of CPU

  @card:EVT-002 @api @op:EventRegistration.registerWalkUp
  Scenario: Staff register someone at the door
    Given a Published Event "Spring Fun Run" happening today with Ticket Type "Adult" at price 0 and 10 spots left
    And no Contact with email "maya.lopez@example.org"
    And a user with the EventStaff permission set group
    When the event staff member registers a walk-up for Maya Lopez, email "maya.lopez@example.org", one "Adult" attendee
    Then a Contact "Maya Lopez" with email "maya.lopez@example.org" exists
    And a Registration on the Event for Maya has Source "Walk-Up", Status "Registered", and Party Size 1
    And it has one Attendee for Maya with Ticket Type "Adult"
    And the answer has status "Registered", a ticketCode, and paymentRequired false
    And the call stays within 10 SOQL queries and 5 DML statements

  @card:EVT-002 @api @op:EventRegistration.registerWalkUp
  Scenario: A walk-up with a known email uses the existing contact
    Given a Published Event "Spring Fun Run" happening today with Ticket Type "Adult" at price 0
    And a Contact "Ana Ruiz" with email "ana.ruiz@example.org"
    And a user with the EventStaff permission set group
    When the event staff member registers a walk-up for Ana Ruiz, email "ana.ruiz@example.org", one "Adult" attendee
    Then no new Contact is created
    And the new Registration's Registrant is the existing Contact "Ana Ruiz"

  @card:EVT-002 @api @op:EventRegistration.registerWalkUp @negative
  Scenario: Register walk up is refused: This ticket is sold out. You can join the waitlist
    Given a Published Event "Spring Fun Run" happening today with Ticket Type "Adult" with Capacity 2
    And 2 Registrations with Status "Registered" on Ticket Type "Adult"
    And a user with the EventStaff permission set group
    When the event staff member registers a walk-up for Maya Lopez with one "Adult" attendee
    Then the call is refused with "PW_Error_Evt_Sold_Out"
    And no Contact, Registration, or Attendee is created

  @card:EVT-002 @api @op:EventRegistration.registerWalkUp @negative
  Scenario: Register walk up is refused when no name is given
    Given a Published Event "Spring Fun Run" happening today with Ticket Type "Adult" at price 0
    And a user with the EventStaff permission set group
    When the event staff member registers a walk-up with no attendees and no last name
    Then the call is refused with "PW_Error_Validation"
    And no Registration is created

  # ---------------------------------------------------------------------------
  # EVT-003 Online: public pages, booking, tickets, cancelling, waitlist
  # ---------------------------------------------------------------------------

  @card:EVT-003 @api @op:EventRegistration.listPublicEvents @public
  Scenario: Published events for the public Events page and the website embed
    Given a Published Event "Spring Fun Run" 21 days from today with Show on Portal checked and Who Can See It "Public"
    And a Draft Event "Fall Gala" 60 days from today
    And a Published Event "Board Dinner" with Who Can See It "Invite Only"
    And a Published Event "Old Picnic" that ended 10 days ago
    And no session
    When anyone lists public events for the next 90 days
    Then the answer lists "Spring Fun Run" only
    And each event carries only the PublicEventView fields: eventId, name, descriptionHtml, startsAt, endsAt, locationName, virtualEvent, spotsLeft, ticketTypes, sessions, shareUrl
    And no answer holds a Registration, Contact, Campaign, or Reserved Spots value
    And the call stays within 4 SOQL queries and 2000 rows

  @card:EVT-003 @api @op:EventRegistration.listPublicEvents @public @negative
  Scenario: List public events is refused when the search text is too long
    Given no session
    When anyone lists public events with search text 81 characters long
    Then the call is refused with "PW_Error_Validation" and status 400

  @card:EVT-003 @api @op:EventRegistration.getPublicEvent @public
  Scenario: One published event page
    Given a Published Event "Spring Fun Run" 21 days from today with Capacity 150 and 140 Registered seats
    And Ticket Types "Adult" at price 0 and "Supporter" at price 25.00 with Capacity 50 and 50 sold
    And an inactive Ticket Type "Staff Comp"
    And a session "5K Run" with Capacity 100
    And no session
    When anyone opens the event page
    Then the answer has name "Spring Fun Run", spotsLeft 10, and a shareUrl
    And ticketTypes list "Adult" and "Supporter" with "Supporter" showing spotsLeft 0, and not "Staff Comp"
    And sessions list "5K Run" with its spotsLeft
    And the answer has only allow-listed fields
    And the call stays within 4 SOQL queries

  @card:EVT-003 @api @op:EventRegistration.getPublicEvent @public @negative
  Scenario: Get public event is refused: This event is not published yet
    Given a Draft Event "Fall Gala" 60 days from today
    And no session
    When anyone opens the event page for "Fall Gala"
    Then the call is refused with "PW_Error_Evt_Not_Published" and status 400
    And the answer holds no field of the Event

  @card:EVT-003 @api @op:EventRegistration.registerPublic @public
  Scenario: Book an event with only an email address; the ticket arrives by email, and the answer is the same for known and unknown emails
    Given a Published Event "Spring Fun Run" 21 days from today with Ticket Type "Adult" at price 0
    And a Contact "Ana Ruiz" with email "ana.ruiz@example.org"
    And no Contact with email "new.person@example.org"
    And no session
    When anyone books one "Adult" ticket with email "ana.ruiz@example.org", and then with email "new.person@example.org", first name "Noa", last name "Park"
    Then both answers are identical: accepted true and the same messageKey
    And both calls take about the same time
    And Ana has a Registration on the Event with Source "Portal", Status "Registered", and a QR Code
    And a new Contact "Noa Park" with email "new.person@example.org" has a Registration on the Event
    And a PW_Event_Ticket email with the QR Code is queued for each of them
    And no answer holds a Registration Id, Contact Id, or ticket code

  @card:EVT-003 @api @op:EventRegistration.registerPublic @public
  Scenario: Book a paid ticket with only an email address
    Given a Published Event "Spring Fun Run" 21 days from today with Ticket Type "Supporter" at price 25.00
    And the payments slot is set up
    And no session
    When anyone books one "Supporter" ticket with email "noa.park@example.org", first name "Noa", last name "Park"
    Then the answer has accepted true
    And Noa's Registration has Amount Due 25.00 and Payment Status "Pending"
    And a checkout request is saved for the Registration: a Payment with Status "Pending", a Request ID, and Request Sent On blank, for the flow to send (PRV-013)

  @card:EVT-003 @api @op:EventRegistration.registerPublic @public @negative
  Scenario: Register public is refused: Sign-ups for this event are closed
    Given a Published Event "Spring Fun Run" whose Registration Closes was yesterday
    And no session
    When anyone books one ticket with email "noa.park@example.org"
    Then the call is refused with "PW_Error_Evt_Registration_Closed" and status 400
    And no Contact, Registration, or Message is created

  @card:EVT-003 @api @op:EventRegistration.registerPublic @public @negative
  Scenario: Register public is refused when someone in the party is too young
    Given a Published Event "Spring Fun Run" with Ticket Type "Adult" with Minimum Age 18
    And no session
    When anyone books two "Adult" tickets with email "noa.park@example.org", one attendee marked as a minor
    Then the call is refused with "PW_Error_Evt_Too_Young"
    And no Registration is created

  @card:EVT-003 @api @op:EventRegistration.registerPublic @public @negative @security
  Scenario: Register public is refused after too many tries from one email and address
    Given a Published Event "Spring Fun Run" with Ticket Type "Adult" at price 0
    And no session
    And Portwood Settings has Public Forms per Hour (One Address) 30, the default
    And the Rate Limit Bucket for email "noa.park@example.org" already holds 30 tries this hour
    When anyone books one more ticket with email "noa.park@example.org"
    Then the call is refused with "PW_Error_Rate_Limited" and status 429
    And no Registration or Message is created

  @card:EVT-003 @api @op:EventRegistration.registerPublic @public @negative
  Scenario: Register public is refused when the email is missing or not an email
    Given a Published Event "Spring Fun Run" with Ticket Type "Adult" at price 0
    And no session
    When anyone books one ticket with email "not-an-email"
    Then the call is refused with "PW_Error_Validation" and status 400
    And no Contact or Registration is created

  @card:EVT-003 @api @op:EventRegistration.registerMe @guest
  Scenario: The signed-in volunteer books an event for themselves and their party
    Given a Published Event "Spring Fun Run" 21 days from today with Ticket Types "Adult" at price 0 and "Child" at price 0
    And the Event has a session "Kids Dash" with Capacity 40
    And a volunteer "Ana Ruiz" is signed in to the portal
    When Ana books one "Adult" ticket for herself and one "Child" ticket for "Leo Ruiz", a minor, in session "Kids Dash"
    Then a Registration on the Event has Registrant Ana, Source "Portal", Status "Registered", Party Size 2, and a QR Code
    And it has an Attendee for Ana and an Attendee with Guest Name "Leo Ruiz" whose Session Choices include "Kids Dash"
    And the answer has status "Registered", the ticketCode, and paymentRequired false
    And a PW_Event_Ticket email is queued for Ana
    And the call stays within 9 SOQL queries and 5 DML statements

  @card:EVT-003 @api @op:EventRegistration.registerMe @guest
  Scenario: The signed-in volunteer joins the waitlist of a full event
    Given a Published Event "Spring Fun Run" with Capacity 2, Waitlist checked, and 2 Registered seats
    And Portwood Settings has Waitlists On checked
    And a volunteer "Ana Ruiz" is signed in to the portal
    When Ana books one "Adult" ticket for herself with joinWaitlist true
    Then Ana's Registration has Status "Waitlisted" and Waitlist Position 1
    And the answer has status "Waitlisted" and no ticketCode
    And a PW_Event_Waitlist_Joined email is queued for Ana

  @card:EVT-003 @api @op:EventRegistration.registerMe @guest @negative
  Scenario: Register me on a full event answers sold out when the person did not ask for the waitlist
    Given a Published Event "Spring Fun Run" with Capacity 2, Waitlist checked, and 2 Registered seats
    And a volunteer "Ana Ruiz" is signed in to the portal
    When Ana books one "Adult" ticket for herself with joinWaitlist false
    Then the call is refused with "PW_Error_Evt_Sold_Out" and status 400
    And no Registration is created for Ana

  @card:EVT-003 @api @op:EventRegistration.registerMe @guest @negative @security
  Scenario: Register me is rate limited after too many bookings in an hour
    Given Portwood Settings has Event Sign-Ups per Hour 10, the default
    And a volunteer "Ana Ruiz" is signed in to the portal and has made 10 bookings in the last hour
    When Ana books one more ticket
    Then the call is refused with "PW_Error_Rate_Limited" and status 429
    And no Registration is created

  @card:EVT-003 @api @op:EventRegistration.registerMe @guest @negative
  Scenario: Register me with no attendees is refused
    Given a Published Event "Spring Fun Run"
    And a volunteer "Ana Ruiz" is signed in to the portal
    When Ana books with an empty attendee list
    Then the call is refused with "PW_Error_Validation" and status 400
    And no Registration is created

  @card:EVT-003 @api @op:EventRegistration.registerMe @guest @negative
  Scenario: Register me is refused when the ticket is sold out and the event has no waitlist
    Given a Published Event "Spring Fun Run" with Waitlist unchecked and Ticket Type "Adult" with Capacity 2 and 2 sold
    And a volunteer "Ana Ruiz" is signed in to the portal
    When Ana books one "Adult" ticket with joinWaitlist true
    Then the call is refused with "PW_Error_Evt_Sold_Out" and status 400
    And no Registration is created for Ana

  @card:EVT-003 @api @op:EventRegistration.registerMe @guest @negative
  Scenario: Register me is refused when a picked session is full
    Given a Published Event "Spring Fun Run" with a session "Kids Dash" with Capacity 1 that already has 1 Attendee
    And a volunteer "Ana Ruiz" is signed in to the portal
    When Ana books one "Adult" ticket in session "Kids Dash"
    Then the call is refused with "PW_Error_Evt_Session_Full"
    And no Registration is created for Ana

  @card:EVT-003 @api @op:EventRegistration.registerMe @guest @negative
  Scenario: Register me is refused when registration is closed or the party is too young
    Given a Published Event "Spring Fun Run" whose Registration Closes was yesterday
    And a Published Event "Night Hike" with Ticket Type "Adult" with Minimum Age 18
    And a volunteer "Ana Ruiz" is signed in to the portal
    When Ana books "Spring Fun Run", and then "Night Hike" with a minor in her party
    Then the first call is refused with "PW_Error_Evt_Registration_Closed" and the second with "PW_Error_Evt_Too_Young"
    And no Registration is created for Ana

  @card:EVT-003 @api @op:EventRegistration.registerMe @guest @negative @security
  Scenario: Register me is refused for an invite-only event the person was not invited to
    Given a Published Event "Board Dinner" with Who Can See It "Invite Only" and no Invite for Ana
    And a volunteer "Ana Ruiz" is signed in to the portal
    When Ana books one ticket on "Board Dinner"
    Then the call is refused with "PW_Error_Not_Found" and Ana stays signed in
    And no Registration is created

  @card:EVT-003 @api @op:EventRegistration.cancelMyRegistration @guest
  Scenario: The signed-in volunteer cancels a booking; the event's waitlist moves up
    Given a Published Event "Spring Fun Run" 21 days from today with Capacity 2 and Waitlist checked
    And Ana has a Registration with Status "Registered" and Party Size 1
    And Ben has a Registration with Status "Registered"
    And Cara has a Registration with Status "Waitlisted" and Waitlist Position 1
    And Dev has a Registration with Status "Waitlisted" and Waitlist Position 2
    And a volunteer "Ana Ruiz" is signed in to the portal
    When Ana cancels her Registration
    Then Ana's Registration has Status "Cancelled"
    And the answer has status "Cancelled"
    And once the queued waitlist run finishes, Cara's Registration has Status "Registered", a QR Code, and no Waitlist Position
    And Dev's Registration has Waitlist Position 1
    And a PW_Registration_Cancelled email is queued for Ana and a PW_Event_Ticket email is queued for Cara
    And the call stays within 5 SOQL queries and 3 DML statements

  @card:EVT-003 @api @op:EventRegistration.cancelMyRegistration @guest @negative @security
  Scenario: Cancel my registration is refused for another person's booking
    Given a Published Event "Spring Fun Run" with a Registration for "Ben Cole" with Status "Registered"
    And a volunteer "Ana Ruiz" is signed in to the portal
    When Ana cancels Ben's Registration by its Id
    Then the call is refused with "PW_Error_Not_Found" and Ana stays signed in
    And Ben's Registration still has Status "Registered"
    And no email is queued

  @card:EVT-003 @api @op:EventRegistration.cancelMyRegistration @guest @negative
  Scenario: Cancel my registration is refused for a booking that was removed
    Given a volunteer "Ana Ruiz" is signed in to the portal
    And the Id of Ana's Registration that was deleted
    When Ana cancels that Registration
    Then the call is refused with "PW_Error_Not_Found"

  @card:EVT-003 @api @op:EventRegistration.listMyTickets @guest
  Scenario: The signed-in volunteer's tickets with QR codes
    Given a volunteer "Ana Ruiz" with a Registration on "Spring Fun Run" at "Riverside Hall" with Party Size 2, QR Code "K7Q2M9XA", and Attendees "Ana Ruiz" and "Leo Ruiz"
    And Ana has a Cancelled Registration on "Book Swap"
    And a volunteer "Ben Cole" with a Registration on "Spring Fun Run"
    And Ana is signed in to the portal
    When Ana lists her tickets
    Then the answer has a ticket for "Spring Fun Run" with ticketCode "K7Q2M9XA", partySize 2, locationName "Riverside Hall", status "Registered", and attendeeNames "Ana Ruiz" and "Leo Ruiz"
    And the "Book Swap" ticket shows status "Cancelled"
    And no ticket belongs to Ben
    And the call stays within 3 SOQL queries

  @card:EVT-003 @api @op:EventRegistration.registerMe @op:EventRegistration.cancelMyRegistration @op:EventRegistration.listMyTickets @guest @negative @security
  Scenario: EventRegistration online refuses a missing, expired, or forged session
    Given a Published Event "Spring Fun Run" with Ticket Type "Adult" and a Registration for "Ana Ruiz"
    And these sessions:
      | session                                  |
      | no session                               |
      | a blank session                          |
      | an expired session for Ana               |
      | a revoked session for Ana                |
      | a forged session                         |
      | a Kiosk session without the self scope   |
    When each session calls registerMe, cancelMyRegistration, and listMyTickets
    Then every call is refused with "PW_Error_Not_Authorized" and status 401
    And no query runs before the refusal
    And no Registration, Attendee, Payment, or Message is created or changed

  @card:EVT-003 @api @op:EventRegistration.promoteEventWaitlists @system
  Scenario: Fill freed spots on events from their waitlists
    Given a Published Event "Spring Fun Run" with Capacity 3, Waitlist checked, 2 Registered seats, and Registrations waitlisted for Cara (position 1) and Dev (position 2)
    And a Published Event "Book Swap" with Capacity 5, 5 Registered seats, and a Registration waitlisted for Eli
    When the system promotes waitlists for both events
    Then Cara's Registration has Status "Registered" and a QR Code
    And Dev's Registration has Status "Waitlisted" and Waitlist Position 1
    And Eli's Registration is still "Waitlisted"
    And a PW_Event_Ticket email is queued for Cara
    And the answer is 1

  @card:EVT-003 @api @op:EventRegistration.promoteEventWaitlists @system @bulk
  Scenario: Fill freed spots on 200 events in one call
    Given 200 Published Events, each with one free spot and one Registration waitlisted at position 1
    When the system promotes waitlists for the 200 events
    Then each of the 200 waitlisted Registrations has Status "Registered"
    And the answer is 200
    And the call stays within 5 SOQL queries, 2 DML statements, and 3000 ms of CPU

  @card:EVT-003 @api @op:EventRegistration.promoteEventWaitlists @system @negative
  Scenario: Promote event waitlists is refused for more than 200 events
    Given 201 Published Events
    When the system promotes waitlists for all 201 events in one call
    Then the call is refused with "PW_Error_Too_Many"
    And no Registration changes

  # ---------------------------------------------------------------------------
  # EVT-004 Create an event (Console wizard)
  # ---------------------------------------------------------------------------

  @card:EVT-004 @api @ui @op:EventRegistration.saveEventDraft @op:EventRegistration.publishEvent
  Scenario: A coordinator publishes a free event with one session
    Given a Program "Community Meals" and a Location "Riverside Hall"
    And a coordinator on the Events screen
    When the coordinator clicks New Event, types the name "Book Swap", the date 14 days from today from 10:00 to 12:00, and the place "Riverside Hall", adds one session "Swap Hour", adds one free ticket type "General" with 60 spots, and clicks Publish on the Review step
    Then an Event "Book Swap" exists with Status "Published", one Event Session "Swap Hour", and one Ticket Type "General" at price 0 with Capacity 60
    And the screen shows the event as Published with its public link
    And the Events list shows "Book Swap" with 0 registered

  @card:EVT-004 @api @ui @op:EventRegistration.saveEventDraft @op:EventRegistration.publishEvent @negative
  Scenario: A paid ticket needs the payment slot set up
    Given a Program "Community Meals"
    And the payments provider slot is not ready
    And a coordinator in the New Event wizard on the Tickets step
    When the coordinator adds a ticket type "Supporter" at price 25.00 and goes on to Publish
    Then the event is not published
    And the step shows the message for "PW_Error_Prv_Slot_Not_Ready" with a link to the Plug in a provider steps
    And a free ticket type can still be published once the paid one is removed

  @card:EVT-004 @ui @op:ShiftGeneration.listPrograms
  Scenario: The New event wizard offers the active programs
    Given a Program "Community Meals" with Status "Active" and a Program "Food Rescue" with Status "Draft"
    And a coordinator in the New Event wizard
    When the coordinator reaches the step that asks which program the event belongs to
    Then the choices come from ShiftGeneration.listPrograms and show "Community Meals"
    And "Food Rescue" is not offered until it is published

  @card:EVT-004 @ui @op:EventRegistration.saveEventDraft @op:EventRegistration.publishEvent
  Scenario: The New event wizard reaches Publish with required answers only
    Given a Program "Community Meals"
    And a coordinator in the New Event wizard
    When the coordinator fills only the required answers and presses only the blue button on every step
    Then the wizard reaches the Review step and Publish
    And saveEventDraft is called with the answers given

  @card:EVT-004 @ui @op:EventRegistration.saveEventDraft
  Scenario: Stop saves an event draft and the wizard resumes it
    Given a coordinator in the New Event wizard who has typed the name "Book Swap" on the About step
    When the coordinator presses the red Stop button
    Then a Wizard Draft is saved
    And reopening New Event resumes at the About step with "Book Swap" filled in
    And Back is shown as a plain link

  @card:EVT-004 @ui @op:EventRegistration.saveEventDraft @negative
  Scenario: The wizard shows an end-before-start error on its step
    Given a coordinator in the New Event wizard on the About step
    When the coordinator sets the end time before the start time and presses the blue button
    Then the About step shows the message for "PW_Error_Shf_Ends_Before_Start" in plain words
    And the wizard stays on the About step

  @card:EVT-004 @ui @op:EventRegistration.publishEvent @negative
  Scenario: The wizard explains that an event needs a ticket type before publishing
    Given a coordinator in the New Event wizard on the Review step with no ticket types
    When the coordinator clicks Publish
    Then the step shows the message for "PW_Error_Evt_No_Tickets" in plain words
    And the event stays a Draft

  @card:EVT-004 @ui @op:EventRegistration.listEvents @a11y
  Scenario: The Events screen and New Event wizard work by keyboard alone
    Given 200 Events in the fixtures
    And a coordinator on the Events screen
    When the coordinator uses only the keyboard to page, sort, and open New Event
    Then every control is reachable with visible focus
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------
  # EVT-005 Check people in at an event (Console door screen)
  # ---------------------------------------------------------------------------

  @card:EVT-005 @api @ui @op:EventRegistration.scanTicket
  Scenario: A scanned ticket checks the person in
    Given a Published Event "Spring Fun Run" happening today
    And a Registration for "Ana Ruiz" with Party Size 2 and QR Code "K7Q2M9XA"
    And a user with the EventStaff permission set group on the Door screen for the event
    When the event staff member scans the ticket "K7Q2M9XA"
    Then the scan box shows a green check with "Ana Ruiz" and a party of 2
    And the checked-in count goes up by 2
    And the Registration has Status "Attended"

  @card:EVT-005 @api @ui @op:EventRegistration.scanTicket
  Scenario: A ticket scanned twice says it was already used
    Given a Published Event "Spring Fun Run" happening today
    And a Registration for "Ana Ruiz" with QR Code "K7Q2M9XA" that was scanned 10 minutes ago
    And a user with the EventStaff permission set group on the Door screen for the event
    When the event staff member scans the ticket "K7Q2M9XA" again
    Then the answer has outcome "AlreadyAdmitted"
    And the screen says the ticket was already used, in words and with an icon, not color alone
    And the checked-in count does not change
    And the Attendees' Checked In At times do not change

  @card:EVT-005 @api @ui @op:EventRegistration.registerWalkUp
  Scenario: A walk-up is registered at the door
    Given a Published Event "Spring Fun Run" happening today with Ticket Type "Adult" at price 0 and spots left
    And a user with the EventStaff permission set group on the Door screen for the event
    When the event staff member clicks Add walk-up and enters "Maya Lopez", "maya.lopez@example.org", one "Adult" ticket
    Then a Registration for Maya with Source "Walk-Up" exists on the Event
    And the screen shows Maya as registered
    And the registered count goes up by 1

  @card:EVT-005 @ui @op:EventRegistration.registerWalkUp @negative
  Scenario: The door screen explains a sold-out ticket
    Given a Published Event "Spring Fun Run" happening today whose only Ticket Type "Adult" is sold out
    And a user with the EventStaff permission set group on the Door screen for the event
    When the event staff member tries to add a walk-up with an "Adult" ticket
    Then the Add walk-up box shows the message for "PW_Error_Evt_Sold_Out" in plain words

  @card:EVT-005 @ui @op:EventRegistration.scanTicket @negative
  Scenario: The door screen explains a blank ticket code
    Given a user with the EventStaff permission set group on the Door screen for an event happening today
    When the event staff member submits the scan box empty
    Then the scan box shows the message for "PW_Error_Validation" in plain words

  @card:EVT-005 @ui @op:EventRegistration.listEvents @a11y
  Scenario: The door screen works by keyboard alone
    Given 200 Events in the fixtures
    And a user with the EventStaff permission set group on the Door screen
    When the user picks an event, types a ticket code, and opens Add walk-up using only the keyboard
    Then every control is reachable with visible focus
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------
  # EVT-006 Register for an event (portal)
  # ---------------------------------------------------------------------------

  @card:EVT-006 @api @ui @op:EventRegistration.listPublicEvents @op:EventRegistration.getPublicEvent @op:EventRegistration.registerPublic @public
  Scenario: A guest registers for a free event
    Given a Published Event "Spring Fun Run" 21 days from today with Ticket Type "Adult" at price 0
    And a guest with no session on the portal
    When the guest clicks Events, opens "Spring Fun Run", clicks Register, and fills in "Noa Park" and "noa.park@example.org"
    Then the page says to check email for the ticket
    And a Registration for Noa exists on the Event with Status "Registered"
    And a PW_Event_Ticket email is queued to "noa.park@example.org"
    And no request on the page carries a session field

  @card:EVT-006 @api @ui @op:EventRegistration.registerMe @op:EventRegistration.listMyTickets @guest
  Scenario: A signed-in volunteer registers in one click
    Given a Published Event "Spring Fun Run" 21 days from today with Ticket Type "Adult" at price 0
    And a volunteer "Ana Ruiz" is signed in to the portal
    When Ana opens "Spring Fun Run" and clicks Register
    Then she is not asked for her name or email
    And her ticket shows under My tickets with its QR code
    And the session goes only in the POST body, never in a URL or a log line

  @card:EVT-006 @api @ui @op:EventRegistration.getPublicEvent @op:EventRegistration.registerMe @guest
  Scenario: A full event offers the waitlist
    Given a Published Event "Spring Fun Run" with Capacity 2, Waitlist checked, and 2 Registered seats
    And a volunteer "Ana Ruiz" is signed in to the portal
    When Ana opens "Spring Fun Run" and clicks Join the waitlist
    Then the page shows she is number 1 on the waitlist
    And Ana's Registration has Status "Waitlisted" and Waitlist Position 1

  @card:EVT-006 @ui @op:EventRegistration.registerMe @guest @security
  Scenario: The events page sends a person with an expired session to Sign in
    Given a Published Event "Spring Fun Run"
    And the browser holds an expired session for Ana
    When Ana clicks Register on "Spring Fun Run" and the answer is 401
    Then the stored session is cleared
    And the page shows Sign in
    And no other signed-in operation is called

  @card:EVT-006 @ui @op:EventRegistration.registerPublic @public @negative
  Scenario: The register form explains closed sign-ups, age limits, and too many tries
    Given a guest with no session on the Register form of "Spring Fun Run"
    When registerPublic answers with "PW_Error_Evt_Registration_Closed", then "PW_Error_Evt_Too_Young", then "PW_Error_Rate_Limited"
    Then the form shows each message in plain words on the step

  @card:EVT-006 @ui @op:EventRegistration.getPublicEvent @public @negative
  Scenario: An unpublished event link says the event is not published yet
    Given a Draft Event "Fall Gala"
    And a guest with no session
    When the guest opens the portal link for "Fall Gala"
    Then the page shows the message for "PW_Error_Evt_Not_Published" in plain words

  @card:EVT-006 @ui @op:EventRegistration.listPublicEvents @public @a11y
  Scenario: The events page works by keyboard, on a small screen, and zoomed in
    Given 200 Published Events in the fixtures
    And a guest with no session
    When the guest pages and sorts the events list with only the keyboard at 320 px wide and at 200% zoom
    Then every control is reachable with visible focus and nothing is cut off
    And axe finds no WCAG 2.1 AA violations

  @card:EVT-006 @api @ui @op:EventRegistration.publishEvent @op:EventRegistration.listPublicEvents @public
  Scenario: The event shows on the portal after publishing
    Given a coordinator has just published the Event "Book Swap" 14 days from today with Show on Portal checked and Who Can See It "Public"
    When a guest with no session opens the portal Events page, which calls EventRegistration.listPublicEvents (built by EVT-003, shown by EVT-006)
    Then "Book Swap" is listed with its date, place, and spots left
    And opening it shows the "General" ticket type

  # ---------------------------------------------------------------------------
  # EVT-007 Report on event registrations
  # ---------------------------------------------------------------------------

  @card:EVT-007 @api @ui
  Scenario: Registrations by event match the event page
    Given a Published Event "Spring Fun Run" with 12 Registrations with Status "Registered", 3 "Waitlisted", 2 "Attended", and 4 "Cancelled"
    And a coordinator
    When the coordinator opens the PW_Registrations_By_Event report (Registrations by Event) in the Portwood Events folder
    Then the "Spring Fun Run" row shows 14 registered, 3 waitlisted, and 4 cancelled
    And those numbers match the EventView counts for the event in listEvents
    And the Portwood Events dashboard (PW_Event_Dashboard) shows the same numbers as the report

  @card:EVT-007 @api @ui
  Scenario: Attendance rate shows per event
    Given a completed Event "Spring Fun Run" with 10 Registrations: 8 "Attended" and 2 "No Show"
    And a completed Event "Book Swap" with 4 Registrations: 1 "Attended", 1 "No Show", and 2 Walk-Up Registrations "Attended"
    And a coordinator
    When the coordinator opens the PW_Attendance_By_Event report (Attendance by Event)
    Then "Spring Fun Run" shows an attendance rate of 80%
    And "Book Swap" shows an attendance rate of 75% and 2 walk-ups

  @card:EVT-007 @api @ui
  Scenario: Paid registrations show their payment status
    Given a Published Event "Spring Fun Run" with paid Registrations whose Payment Status is "Paid" (3), "Pending" (2), "Failed" (1), and "Refunded" (1), and 5 free Registrations with Payment Status "Not Needed"
      """
      Registration = PW_Registration__c (PW_Payment_Status__c, PW_Amount_Due__c)
      Payment = PW_Payment__c (PW_Registration__c, PW_Status__c, PW_Amount__c)
      """
    And a coordinator
    When the coordinator opens the PW_Event_Payments report (Event Payments) for the event
    Then the report groups the 7 paid Registrations by Payment Status with those counts
    And the free Registrations are not counted as paid

  @card:EVT-007 @api @ui @negative @security
  Scenario: A user with no Portwood permission set cannot open the event reports
    Given a user with no Portwood permission set
    When that user opens the Portwood Events report folder and the Events dashboard folder
    Then neither folder is shown to them

  @card:EVT-007 @api @bulk
  Scenario: Event reports run with 2,000 registrations
    Given 20 Published Events with 2,000 Registrations and Attendees between them from the sample data
    And a coordinator
    When the coordinator runs each report in the Portwood Events folder
    Then every report finishes inside the standard report limits
    And no report uses a field that a Portwood permission set hides

  # ---------------------------------------------------------------------------------------------
  # A12: ticket types for staff, the waitlist place, sold out, and paid seats from the waitlist
  # ---------------------------------------------------------------------------------------------

  @card:EVT-009 @api @op:EventRegistration.listEvents
  Scenario: Staff see each ticket type with the seats it has left
    Given a Published Event "Spring Fun Run" today with Ticket Types "Adult" at price 0 with Capacity 50 and "Supporter" at price 25.00 with no capacity
    And 12 Registered seats on "Adult" and an inactive Ticket Type "Staff Comp"
    And event staff with the PW_Event_Staff permission set group
    When the event staff list today's events
    Then "Spring Fun Run" has ticketTypes "Adult" (price 0, remaining 38) and "Supporter" (price 25.00, remaining blank), and not "Staff Comp"
    And the call stays within 4 SOQL queries

  @card:EVT-010 @api @op:EventRegistration.registerMe @guest
  Scenario: Joining the waitlist answers the place in line
    Given a Published Event "Spring Fun Run" with Capacity 2, Waitlist checked, 2 Registered seats, and one person already waiting
    And Portwood Settings has Waitlists On checked
    And Ana is signed in to the portal
    When Ana books one "Adult" ticket for herself with joinWaitlist true
    Then the answer has status "Waitlisted" and waitlistPosition 2

  @card:EVT-010 @api @op:EventRegistration.registerPublic @public @negative
  Scenario: A sold-out public booking is refused when the guest did not ask to wait
    Given a Published Event "Spring Fun Run" with Ticket Type "Adult" with Capacity 2 and 2 sold
    And no session
    When anyone books one "Adult" ticket with email "noa.park@example.org" and joinWaitlist false
    Then the call is refused with "PW_Error_Evt_Sold_Out" and status 400
    And no Contact, Registration, or Message is created
    And a known volunteer's email gets the same answer

  @card:EVT-011 @api @op:EventRegistration.promoteEventWaitlists @system
  Scenario: A paid seat from the waitlist is held until it is paid
    Given a Published Event "Spring Fun Run" with Ticket Type "Supporter" at price 25.00, Capacity 2, and Waitlist checked
    And the payments slot is set up and Portwood Settings has Paid Seat Hold Hours 48
    And Cara is first on the waitlist for "Supporter"
    When a "Supporter" seat is cancelled and the system runs promoteEventWaitlists
    Then Cara's Registration has Status "Registered", Payment Status "Pending", Amount Due 25.00, and Hold Expires 48 hours from now
      """
      Registration = PW_Registration__c (PW_Status__c, PW_Payment_Status__c, PW_Amount_Due__c, PW_Hold_Expires__c)
      """
    And a checkout request is saved for Cara's Registration (a Pending Payment with a Request ID), for the flow to send (PRV-013)
    And a PW_Event_Seat_Held email is queued for Cara with the deadline, and no PW_Event_Ticket yet

  @card:EVT-011 @api @op:EventRegistration.promoteEventWaitlists @system @negative
  Scenario: An unpaid held seat goes to the next person
    Given Cara's held "Supporter" seat has Hold Expires 1 hour ago and Payment Status "Pending"
    And Dev is next on the waitlist
    When PW_EventHoldJob runs
    Then Cara's Registration has Status "Cancelled" and Payment Status "Expired", and a PW_Event_Hold_Expired email is queued for her
    And Dev's Registration is now held for payment, with a PW_Event_Seat_Held email

  @card:EVT-011 @api @op:EventRegistration.cancelMyRegistration @guest
  Scenario: A cancelled seat goes to the next person through a queued run
    Given a Published Event "Spring Fun Run" 21 days from today with Capacity 2 and Waitlist checked
    And Ana and Ben each have a Registration with Status "Registered"
    And Cara has a Registration with Status "Waitlisted" and Waitlist Position 1
    And a volunteer "Ana Ruiz" is signed in to the portal
    When Ana cancels her Registration
    Then the answer has status "Cancelled" and one PW_EventWaitlistQueue job is queued for "Spring Fun Run"
    And once it runs, Cara's Registration has Status "Registered", a QR Code, and no Waitlist Position, and a PW_Event_Ticket email is queued for her

  @card:EVT-011 @api @op:EventRegistration.promoteEventWaitlists @system
  Scenario: The hourly hold job fills a free spot someone is waiting for
    Given a Published Event "Book Swap" with Capacity 5, 4 Registered seats, no held seats, and Eli waitlisted at position 1
    When PW_EventHoldJob runs
    Then Eli's Registration has Status "Registered" and no Waitlist Position, and a PW_Event_Ticket email is queued for Eli

