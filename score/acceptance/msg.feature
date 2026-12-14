# Acceptance scenarios for the Messaging module (MSG).
# Contract: score/contracts/messaging.yaml. Cards: score/tasks/msg.yaml.
# Tags and step conventions: score/acceptance/README.md.

@module:msg
Feature: Messages, reminders, and how volunteers want to hear from us
  Portwood sends email through Salesforce only; there is no SMS. Every message is logged. A bulk
  send waits five minutes so a coordinator can stop it. Reminders go out before shifts and events.
  Volunteers can reply, and coordinators answer from the Messages screen. Volunteers choose how
  they hear from the org, use one-click links in emails, and get a private calendar feed.

  # ---------------------------------------------------------------------------
  # MSG-001: Sends part (PW_MessagingSendsService)
  # ---------------------------------------------------------------------------

  @card:MSG-001 @api @op:Messaging.sendTemplated @system
  Scenario: Send templated emails for other services, honoring opt-in, quiet hours, language, and the daily limit
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And the Portwood Settings Quiet Hours Start is 21 and Quiet Hours End is 8
    And the time in the org's Default Time Zone is 22:30
    And these volunteers:
      | name       | Email           | Preferred Language (PW_Preferred_Language__c) | Email Opt Out (HasOptedOutOfEmail) |
      | Ava Reed   | ava@example.org | en_US                                          | false                              |
      | Eva Ruiz   | eva@example.org | es                                             | false                              |
      | Ned Nomail |                 | en_US                                          | false                              |
    When the system calls Messaging.sendTemplated with:
      """json
      {
        "sends": [
          { "contactId": "{Contact Ava Reed}", "templateKey": "PW_Shift_Confirmation", "relatedRecordId": "{Shift Saturday Sort}", "mergeValues": { "shiftName": "Saturday Sort" } },
          { "contactId": "{Contact Eva Ruiz}", "templateKey": "PW_Shift_Confirmation", "relatedRecordId": "{Shift Saturday Sort}", "mergeValues": { "shiftName": "Saturday Sort" } },
          { "contactId": "{Contact Ned Nomail}", "templateKey": "PW_Shift_Confirmation", "relatedRecordId": "{Shift Saturday Sort}", "mergeValues": {} }
        ]
      }
      """
    Then the call returns 3 RecordResults: success for "Ava Reed" and "Eva Ruiz", and a failure with an errorKey for "Ned Nomail"
    And a Message with Status "Queued", Template "PW_Shift_Confirmation", and Related Record ID set to Shift "Saturday Sort" is logged for "Ava Reed" and "Eva Ruiz"
    And neither email goes out before 08:00 in the org's Default Time Zone
    And the Message for "Eva Ruiz" uses the Spanish version of the template
    And no email went through any provider other than Salesforce

  @card:MSG-001 @api @op:Messaging.sendTemplated @system
  Scenario: Templated sends skip people who opted out
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Cy Lane" with Email Opt Out checked
    When the system calls Messaging.sendTemplated with one send to "Cy Lane" for template "PW_Shift_Confirmation"
    Then the call returns one RecordResult with success false and an errorKey
    And no email is handed to Salesforce for "Cy Lane"

  @card:MSG-001 @api @op:Messaging.sendTemplated @system @security
  Scenario: Merge values are HTML-escaped, and links are removed from a person's note
    Given an Active volunteer "Dev Shah" with Email "dev.shah@example.org" and Preferred Language "en_US"
    When the system calls Messaging.sendTemplated with templateKey "PW_Friend_Invite" for Dev, senderName "Ana <b>Ruiz</b>", and note "Join me! <a href='https://evil.example.com'>here</a> https://evil.example.com/x www.evil.example.com mailto:x@evil.example.com"
    Then the queued Message's HTML body shows "Ana &lt;b&gt;Ruiz&lt;/b&gt;" as text, never as markup
    And the note keeps "Join me!" and holds no http, https, www, or mailto link, and no anchor
    And the plain-text body holds no link from the note either
    And the email handed to Salesforce has the template's own joinLink, and the logged Message has "(hidden for security)" in its place, because joinLink is secret

  @card:MSG-001 @api @op:Messaging.sendTemplated @system @security
  Scenario: Sign-in and email-change mail goes at once, and its secrets reach only the email
    Given the Portwood Settings Quiet Hours Start is 21 and Quiet Hours End is 8, and it is 22:30 in the org's Default Time Zone
    And a volunteer "Ava Reed" with Email "ava@example.org", Email Opt Out checked, and Preferred Channel "Portal Only"
    When the system calls PW_MessagingSendsService.sendUrgent (A29; sendTemplated refuses urgent templates) with:
      """json
      {
        "sends": [
          { "contactId": "{Contact Ava Reed}", "templateKey": "PW_Login_Link", "mergeValues": { "loginDigits": "48213907", "loginLink": "https://portal.example.org/sign-in#link=K7Q2M9XA", "minutes": "15" } },
          { "contactId": "{Contact Ava Reed}", "templateKey": "PW_Address_Change_Approve", "mergeValues": { "newEmail": "ava.new@example.org", "approveLink": "https://portal.example.org/confirm-email#link=P3W8R2TZ", "minutes": "30" } }
        ]
      }
      """
    Then both rows succeed and both emails are handed to Salesforce now, not held for quiet hours or skipped for Email Opt Out or Portal Only
    And the emails hold "48213907", "K7Q2M9XA", and "P3W8R2TZ"
    And neither logged Message (PW_Message__c.PW_Body__c), no Error Log, and no debug output holds "48213907", "K7Q2M9XA", or "P3W8R2TZ"; each logged Message has "(hidden for security)" in their place
    And when the daily email limit is used up, the same sends fail their rows with "PW_Error_Msg_Daily_Limit" and nothing is held to send later

  @card:MSG-001 @api @op:Messaging.sendTemplated @system
  Scenario: Mail to a plain address is written in the language the sender names
    Given no Contact or User has the address "eva.nueva@example.org"
    When the system calls Messaging.sendTemplated with one send to emailAddress "eva.nueva@example.org", language "es", and template "PW_Address_Change_Verify"
    Then the email uses the Spanish version of the template
    And the same send with no language uses the English version

  @card:MSG-001 @api @op:Messaging.sendTemplated @system @negative
  Scenario: Send templated is refused when Salesforce's daily email limit is reached
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And Salesforce's daily single-email limit for the org is used up
    When the system calls Messaging.sendTemplated with one send to "Ava Reed" for template "PW_Shift_Confirmation"
    Then the call is refused with "PW_Error_Msg_Daily_Limit"
    And the Message for "Ava Reed" stays Queued to send tomorrow

  @card:MSG-001 @api @op:Messaging.sendTemplated @system @negative
  Scenario: Send templated is refused for more than 200 sends
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And 201 volunteers with email addresses
    When the system calls Messaging.sendTemplated with one send to each of the 201 volunteers
    Then the call is refused with "PW_Error_Too_Many"
    And no Message is logged

  @card:MSG-001 @api @op:Messaging.sendTemplated @system @bulk
  Scenario: Send 200 templated emails in one call
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And 200 volunteers with email addresses
    When the system calls Messaging.sendTemplated with one send to each of the 200 volunteers
    Then the call returns 200 RecordResults with success true
    And the call uses at most 4 SOQL queries, 1 DML statement, and 5000 ms of CPU

  @card:MSG-001 @api @op:Messaging.releaseHeldSends @system
  Scenario: Send bulk batches whose five-minute hold has passed
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a Bulk Send "Parking has moved" queued 6 minutes ago to "Ava Reed" and "Ben Ortiz"
    And a Bulk Send "Still held" queued 1 minute ago to "Ava Reed"
    When the system calls Messaging.releaseHeldSends with asOf now
    Then the call returns 2
    And Bulk Send "Parking has moved" has Status "Sent" and its Messages have Status "Sent" and a Sent At
    And Bulk Send "Still held" still has Status "Scheduled" and its Message is still Queued

  @card:MSG-001 @api @op:Messaging.releaseHeldSends @system @bulk
  Scenario: The held send job releases 200 messages in one batch
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a Bulk Send queued 6 minutes ago to 200 volunteers with email addresses
    When PW_HeldSendJob runs one batch of 200
    Then the batch stays within 3 SOQL queries, 2 DML statements, and 8000 ms of CPU
    And all 200 Messages have Status "Sent"

  # ---------------------------------------------------------------------------
  # MSG-007: Broadcasts part (PW_MessagingBroadcastsService)
  # ---------------------------------------------------------------------------

  @card:MSG-007 @api @op:Messaging.previewAudience
  Scenario: Count who a message would reach, and who is skipped for opt-out or no email
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And Shift "Saturday Sort" has Confirmed Assignments for these volunteers:
      | name       | Email            | Email Opt Out (HasOptedOutOfEmail) |
      | Ava Reed   | ava@example.org  | false                              |
      | Ben Ortiz  | ben@example.org  | false                              |
      | Cy Lane    | cy@example.org   | true                               |
      | Ned Nomail |                  | false                              |
    When "Casey Coordinator" calls Messaging.previewAudience with:
      """json
      { "query": { "kind": "Shift", "recordId": "{Shift Saturday Sort}", "contactIds": [] } }
      """
    Then the call succeeds and returns an AudiencePreview with count 2, optedOut 1, and noEmail 1
    And sampleNames holds "Ava Reed" and "Ben Ortiz"
    And no Message was logged

  @card:MSG-007 @api @op:Messaging.previewAudience @negative
  Scenario: Preview audience is refused when the audience has no record
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    When "Casey Coordinator" calls Messaging.previewAudience with kind "Shift" and no recordId
    Then the call is refused with "PW_Error_Validation"

  @card:MSG-007 @api @op:Messaging.previewAudience @negative @security
  Scenario: Preview audience runs in user mode
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Una Unlisted" with no Portwood permission set
    And Shift "Saturday Sort" has 3 Confirmed Assignments
    When "Una Unlisted" calls Messaging.previewAudience for Shift "Saturday Sort"
    Then the call returns count 0 or is refused

  @card:MSG-007 @api @op:Messaging.sendMessage
  Scenario: Queue a bulk message, held five minutes so it can be stopped
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And the Portwood Settings Bulk Send Wait (Minutes) is 5
    And Shift "Saturday Sort" has Confirmed Assignments for "Ava Reed", "Ben Ortiz", "Cy Lane", and "Dee Diaz"
    And "Cy Lane" has Email Opt Out checked, "Dee Diaz" has Preferred Channel "Portal Only", and "Ava Reed" has News Email Opt-In unchecked
    When "Casey Coordinator" calls Messaging.sendMessage with:
      """json
      {
        "draft": {
          "audience": { "kind": "Shift", "recordId": "{Shift Saturday Sort}", "contactIds": [] },
          "subject": "Parking has moved",
          "bodyHtml": "<p>Please park behind the warehouse.</p>"
        }
      }
      """
    Then the call succeeds and returns a SendResult with queued 2, skippedOptOut 2, and stopUntil 5 minutes from now
    And one Bulk Send (PW_Broadcast__c) is saved with:
      | field                          | value               |
      | Subject (PW_Subject__c)        | Parking has moved   |
      | Kind (PW_Kind__c)              | Operational         |
      | Status (PW_Status__c)          | Scheduled           |
      | Send At (PW_Send_At__c)        | 5 minutes from now  |
      | Recipients (PW_Recipient_Count__c) | 2               |
      | Shift (PW_Shift__c)            | Saturday Sort       |
    And a Message with Status "Queued" and Bulk Send set to it is logged for "Ava Reed" and "Ben Ortiz"
    And no email has been handed to Salesforce yet

  @card:MSG-007 @api @op:Messaging.sendMessage @negative
  Scenario: Send message is refused: Nobody in that group can get email right now
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And Shift "Saturday Sort" has Confirmed Assignments only for "Cy Lane", who has Email Opt Out checked, and "Ned Nomail", who has no email
    When "Casey Coordinator" calls Messaging.sendMessage to Shift "Saturday Sort" with subject "Hello" and a body
    Then the call is refused with "PW_Error_Msg_No_Recipients"
    And no Bulk Send is saved

  @card:MSG-007 @api @op:Messaging.sendMessage @negative
  Scenario: Send message is refused: Add a subject and a message
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And Shift "Saturday Sort" has a Confirmed Assignment for "Ava Reed"
    And these cases, each tried on its own:
      | subject | body          |
      |         | <p>Hello</p>  |
      | Hello   |               |
      |         |               |
    When "Casey Coordinator" calls Messaging.sendMessage to Shift "Saturday Sort" with subject the case's subject and bodyHtml the case's body
    Then the call is refused with "PW_Error_Msg_Empty_Message"
    And no Bulk Send is saved

  @card:MSG-007 @api @op:Messaging.sendMessage @negative
  Scenario: Send message is refused for a send time in the past
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And Shift "Saturday Sort" has a Confirmed Assignment for "Ava Reed"
    When "Casey Coordinator" calls Messaging.sendMessage to Shift "Saturday Sort" with sendAt yesterday
    Then the call is refused with "PW_Error_Validation"

  @card:MSG-007 @api @op:Messaging.sendMessage
  Scenario: A News bulk send goes only to people who opted in to news email
    Given the default Portwood Settings
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And volunteers "Ava Reed" with News Email Opt-In checked, "Ben Ortiz" with it unchecked, and "Dee Diaz" with it checked and Preferred Channel "Portal Only", none with a shift in 90 days
    When "Casey Coordinator" calls Messaging.sendMessage to the NoShiftInDays audience with days 90, subject "We miss you", a body, and no kind
    Then the call succeeds and returns a SendResult with queued 1 and skippedOptOut 2
    And the Bulk Send has Kind "News", and only "Ava Reed" has a Queued Message
    And the same send with kind "News" to Shift "Saturday Sort" also skips everyone without News Email Opt-In

  @card:MSG-007 @api @op:Messaging.sendMessage @negative
  Scenario: Operational is only for a roster, and the Tag audience waits for tags
    Given the default Portwood Settings
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with no shift in 90 days
    And these cases, each tried on its own:
      | audience kind  | kind        |
      | NoShiftInDays  | Operational |
      | Contacts       | Operational |
      | Tag            |             |
    When "Casey Coordinator" calls Messaging.sendMessage with the case's audience kind and kind, a subject, and a body
    Then the call is refused with "PW_Error_Validation"
    And no Bulk Send is saved

  @card:MSG-007 @api @op:Messaging.stopSend
  Scenario: Stop a held bulk send (the red Stop sending button on Home)
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Casey Coordinator" queued a Bulk Send "Parking has moved" to 2 people 1 minute ago
    When "Casey Coordinator" calls Messaging.stopSend with:
      """json
      { "batchId": "{Bulk Send Parking has moved}" }
      """
    Then the call returns 2
    And Bulk Send "Parking has moved" has Status "Stopped"
    And both of its Messages have Status "Stopped"
    And no email is sent when the held sends are released later

  @card:MSG-007 @api @op:Messaging.stopSend @negative
  Scenario: Stop send is refused when the messages already went out
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a Bulk Send "Parking has moved" with Status "Sent" whose Messages have Status "Sent"
    When "Casey Coordinator" calls Messaging.stopSend for Bulk Send "Parking has moved"
    Then the call is refused with "PW_Error_Msg_Too_Late_To_Stop"

  @card:MSG-007 @api @op:Messaging.stopSend @negative
  Scenario: Stop send is refused for a send that does not exist
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    When "Casey Coordinator" calls Messaging.stopSend with the Id of a deleted Bulk Send
    Then the call is refused with "PW_Error_Not_Found"

  @card:MSG-007 @api @op:Messaging.listPendingSends
  Scenario: Held bulk sends that can still be stopped
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a Bulk Send "Parking has moved" queued 1 minute ago to 2 people by "Casey Coordinator"
    And a Bulk Send "Old news" with Status "Sent"
    And a Bulk Send "Never mind" with Status "Stopped"
    When "Casey Coordinator" calls Messaging.listPendingSends
    Then the call returns one PendingSend with subject "Parking has moved", recipients 2, createdByName "Casey Coordinator", sendsAt 4 minutes from now, and kind "Operational"

  @card:MSG-007 @api @op:Messaging.sendReminders @system
  Scenario: Send shift and event reminders whose lead time has come
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And the Portwood Settings First Reminder (Hours Before) is 24 and Second Reminder (Hours Before) is 2
    And a Shift "Tomorrow Sort" for Role "Sorter" that starts 23 hours from now
    And "Ava Reed" has a Confirmed Assignment on "Tomorrow Sort" with Shift Reminders checked
    And "Ben Ortiz" has a Confirmed Assignment on "Tomorrow Sort" with Shift Reminders unchecked
    And "Cy Lane" has a Cancelled Assignment on "Tomorrow Sort"
    When the system calls Messaging.sendReminders with asOf now
    Then the call returns 1
    And a reminder Message with template PW_Shift_Reminder and Related Record ID set to "Ava Reed"'s Assignment is logged for "Ava Reed"
    And "Ava Reed"'s Assignment has Reminders Sent (PW_Reminders_Sent__c) 1
    And no reminder Message is logged for "Ben Ortiz" or "Cy Lane"

  @card:MSG-007 @api @op:Messaging.sendReminders @system
  Scenario: Each reminder is sent only once per lead time
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And the Portwood Settings First Reminder (Hours Before) is 24 and Second Reminder (Hours Before) is 2
    And "Ava Reed" has a Confirmed Assignment on a Shift that starts 23 hours from now
    And the system already called Messaging.sendReminders with asOf now
    When the system calls Messaging.sendReminders again with asOf 30 minutes later
    Then the call returns 0
    And "Ava Reed" has exactly one reminder Message for that Assignment

  @card:MSG-007 @api @op:Messaging.sendReminders @system @bulk
  Scenario: The reminder job handles 200 assignments in one batch
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And 200 Confirmed Assignments on Shifts that start 23 hours from now, each person with Shift Reminders checked
    When PW_ReminderJob runs one batch of 200
    Then the batch stays within 5 SOQL queries, 2 DML statements, and 8000 ms of CPU
    And 200 reminder Messages are logged

  # ---------------------------------------------------------------------------
  # MSG-002: Inbox part (PW_MessagingInboxService)
  # ---------------------------------------------------------------------------

  @card:MSG-002 @api @op:Messaging.listThreads
  Scenario: Conversations for the Messages screen
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Ava Reed" sent an Inbound Message "Can I bring my son?" 1 hour ago that nobody has read
    And "Ben Ortiz" sent an Inbound Message "Thanks!" 2 days ago that "Casey Coordinator" has read
    When "Casey Coordinator" calls Messaging.listThreads with:
      """json
      { "query": { "unreadOnly": false, "limitCount": 50 } }
      """
    Then the call returns 2 ThreadViews, "Ava Reed" first with unread 1, then "Ben Ortiz" with unread 0

  @card:MSG-002 @api @op:Messaging.listThreads
  Scenario: List threads shows only unread conversations when asked
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Ava Reed" has an unread Inbound Message and "Ben Ortiz" has only read Messages
    When "Casey Coordinator" calls Messaging.listThreads with unreadOnly true and limitCount 50
    Then the call returns only the thread for "Ava Reed"

  @card:MSG-002 @api @op:Messaging.listThreads @negative
  Scenario: List threads is refused for a bad limit
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    When "Casey Coordinator" calls Messaging.listThreads with unreadOnly false and limitCount 0
    Then the call is refused with "PW_Error_Validation"

  @card:MSG-002 @api @op:Messaging.listThreads @negative @security
  Scenario: List threads runs in user mode
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Una Unlisted" with no Portwood permission set
    And "Ava Reed" has an unread Inbound Message
    When "Una Unlisted" calls Messaging.listThreads with unreadOnly false and limitCount 50
    Then the call returns no threads or is refused

  @card:MSG-002 @api @op:Messaging.listThreads @bulk
  Scenario: List threads with 200 conversations stays in budget
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And 200 volunteers who each sent an Inbound Message
    When "Casey Coordinator" calls Messaging.listThreads with unreadOnly false and limitCount 200
    Then the call returns 200 ThreadViews
    And the call uses at most 3 SOQL queries, 0 DML statements, and 1500 ms of CPU

  @card:MSG-002 @api @op:Messaging.replyToVolunteer
  Scenario: A coordinator answers a volunteer; the reply is logged on the thread
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Ava Reed" sent an Inbound Message "Can I bring my son?" with Thread Key "T-1"
    When "Casey Coordinator" calls Messaging.replyToVolunteer with:
      """json
      { "reply": { "contactId": "{Contact Ava Reed}", "inReplyToId": "{Message Can I bring my son?}", "bodyText": "Yes, if he is 12 or older." } }
      """
    Then the call returns a MessageView with direction "Outbound" for "Ava Reed"
    And an Outbound Message with Thread Key "T-1", Sent By "Casey Coordinator", and Body "Yes, if he is 12 or older." is logged for "Ava Reed"

  @card:MSG-002 @api @op:Messaging.replyToVolunteer @negative
  Scenario: Reply to volunteer is refused: Salesforce's daily email limit is reached. The rest will send tomorrow
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And Salesforce's daily single-email limit for the org is used up
    And "Ava Reed" sent an Inbound Message "Can I bring my son?"
    When "Casey Coordinator" calls Messaging.replyToVolunteer for "Ava Reed" with bodyText "Yes."
    Then the call is refused with "PW_Error_Msg_Daily_Limit"

  @card:MSG-002 @api @op:Messaging.replyToVolunteer @negative
  Scenario: Reply to volunteer is refused for an empty reply
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    When "Casey Coordinator" calls Messaging.replyToVolunteer for "Ava Reed" with a blank bodyText
    Then the call is refused with "PW_Error_Validation"
    And no Message is logged

  @card:MSG-002 @api @op:Messaging.listMyMessages @guest
  Scenario: The signed-in volunteer's conversation with the org
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Ava Reed" sent an Inbound Message "Can I bring my son?" and "Casey Coordinator" answered "Yes."
    And "Ben Ortiz" has his own Messages with the org
    And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
    When "Ava Reed" posts to portwood/v1/messaging/listMyMessages
    Then the answer is HTTP 200 with 2 MessageViews, both for "Ava Reed"
    And no Message for "Ben Ortiz" is in the answer

  @card:MSG-002 @api @op:Messaging.replyAsVolunteer @guest
  Scenario: The signed-in volunteer writes to the org from the portal
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
    When "Ava Reed" posts to portwood/v1/messaging/replyAsVolunteer with:
      """json
      { "bodyText": "I will be 10 minutes late." }
      """
    Then the answer is HTTP 200 with a MessageView whose direction is "Inbound"
    And an Inbound Message with Channel "Portal", Status "Received", and Body "I will be 10 minutes late." is logged for "Ava Reed"

  @card:MSG-002 @api @op:Messaging.replyAsVolunteer @guest @negative @security
  Scenario: A volunteer cannot reply on another person's thread
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Ben Ortiz" has a Message "Private note to Ben"
    And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
    When "Ava Reed" posts to portwood/v1/messaging/replyAsVolunteer with bodyText "Hi" and inReplyToId the Id of "Private note to Ben"
    Then the answer is HTTP 404 with label key "PW_Error_Not_Found"
    And no Message is logged

  @card:MSG-002 @api @op:Messaging.replyAsVolunteer @guest @negative
  Scenario: Reply as volunteer is refused for an empty message
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
    When "Ava Reed" posts to portwood/v1/messaging/replyAsVolunteer with a blank bodyText
    Then the answer is HTTP 400 with label key "PW_Error_Validation"

  @card:MSG-002 @api @op:Messaging.replyAsVolunteer @guest @negative
  Scenario: Reply as volunteer is rate limited
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
    And "Ava Reed" already sent messages up to the limit from one IP address in this window
    When "Ava Reed" posts to portwood/v1/messaging/replyAsVolunteer with bodyText "One more"
    Then the answer is HTTP 429 with label key "PW_Error_Rate_Limited"
    And no Message is logged

  @card:MSG-002 @api @op:Messaging.listMyMessages @op:Messaging.replyAsVolunteer @guest @negative @security
  Scenario: Messaging inbox refuses a missing, expired, or forged session
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed"
    And these cases, each tried on its own:
      | operation        | session                                                                   |
      | listMyMessages   | no session                                                                |
      | listMyMessages   | a blank session                                                           |
      | listMyMessages   | a portal session with Sign-In Type "Magic Link" that expired 1 minute ago |
      | listMyMessages   | a portal session with Sign-In Type "Magic Link" that was revoked          |
      | listMyMessages   | a forged session key that matches no Portal Session                       |
      | replyAsVolunteer | no session                                                                |
      | replyAsVolunteer | a portal session with Sign-In Type "Magic Link" that expired 1 minute ago |
      | replyAsVolunteer | a forged session key that matches no Portal Session                       |
      | replyAsVolunteer | a portal session with Sign-In Type "Kiosk" (no self scope)                |
    And "Ava Reed" has the case's session
    When the portal posts to portwood/v1/messaging/the case's operation with that session
    Then the answer is HTTP 401 with label key "PW_Error_Not_Authorized"
    And no query ran in the Messaging service

  # ---------------------------------------------------------------------------
  # MSG-003: Preferences part (PW_MessagingPreferencesService)
  # ---------------------------------------------------------------------------

  @card:MSG-003 @api @op:Messaging.getMyPreferences @guest
  Scenario: The signed-in volunteer's notification preferences
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with News Email Opt-In checked and Preferred Language "es"
    And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
    When "Ava Reed" posts to portwood/v1/messaging/getMyPreferences
    Then the answer is HTTP 200 with NotificationPreferences whose emailOptIn is true and preferredLanguage is "es"

  @card:MSG-003 @api @op:Messaging.getMyPreferences @guest @bulk
  Scenario: Get my preferences stays in budget with 200 other volunteers in the org
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And 200 other volunteers with Messages and preferences
    And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
    When "Ava Reed" posts to portwood/v1/messaging/getMyPreferences
    Then the answer holds only "Ava Reed"'s preferences
    And the call uses at most 1 SOQL query, 0 DML statements, and 200 ms of CPU

  @card:MSG-003 @api @op:Messaging.saveMyPreferences @guest
  Scenario: Save the signed-in volunteer's notification preferences
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed" with News Email Opt-In checked and Preferred Language "en_US"
    And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
    When "Ava Reed" posts to portwood/v1/messaging/saveMyPreferences with:
      """json
      {
        "preferences": {
          "emailOptIn": false,
          "remindersOn": true,
          "preferredChannel": "Email",
          "preferredLanguage": "es",
          "quietHoursStart": 22,
          "quietHoursEnd": 7,
          "reminderLeadHours": 24
        }
      }
      """
    Then the answer is HTTP 200 with the saved NotificationPreferences
    And Contact "Ava Reed" has News Email Opt-In (PW_Email_Opt_In__c) unchecked and Preferred Language (PW_Preferred_Language__c) "es"
    And Contact "Ava Reed" has Quiet Hours Start (PW_Quiet_Start_Hour__c) 22, Quiet Hours End (PW_Quiet_End_Hour__c) 7, and First Reminder (PW_Reminder_Lead_Hours__c) 24

  @card:MSG-003 @api @op:Messaging.saveMyPreferences @guest @negative
  Scenario: Save my preferences is refused for bad answers
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
    And these cases, each tried on its own:
      | bad answer                         |
      | preferredLanguage "klingon"        |
      | preferredChannel "Text Message"    |
      | quietHoursStart 25                 |
      | reminderLeadHours 0                |
    When "Ava Reed" posts to portwood/v1/messaging/saveMyPreferences with the case's bad answer
    Then the answer is HTTP 400 with label key "PW_Error_Validation"
    And Contact "Ava Reed" is unchanged

  @card:MSG-003 @api @op:Messaging.saveMyPreferences @guest @negative
  Scenario: Save my preferences changes only the signed-in volunteer
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And volunteers "Ava Reed" and "Ben Ortiz", both with News Email Opt-In checked
    And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
    When "Ava Reed" posts to portwood/v1/messaging/saveMyPreferences with emailOptIn false and an extra field "contactId" set to "Ben Ortiz"
    Then the answer is HTTP 400 or 401 and "Ben Ortiz" still has News Email Opt-In checked

  @card:MSG-003 @api @op:Messaging.newMyCalendarFeed @op:Messaging.getMyCalendarFeed @guest @security
  Scenario: A volunteer turns on a private calendar link and sees it only once
    Given the default Portwood Settings
    And a volunteer "Ava Reed" with a blank Calendar Feed Digest
    And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
    When "Ava Reed" posts to portwood/v1/messaging/newMyCalendarFeed
    Then the answer is HTTP 200 with feedOn true, createdOn today, and a feedPath "/services/apexrest/portwood/v1/calendar/<key>.ics" whose key is 43 base64url characters
    And Contact "Ava Reed" has a Calendar Feed Digest that is the SHA-256 of that key, not the key itself, and Calendar Feed Made On today
    When "Ava Reed" posts to portwood/v1/messaging/getMyCalendarFeed
    Then the answer is HTTP 200 with feedOn true, createdOn today, and feedPath null
    And that call saved nothing

  @card:MSG-003 @api @op:Messaging.newMyCalendarFeed @op:Messaging.renderCalendarFeed @guest @public @security
  Scenario: A new calendar link stops the old one
    Given the default Portwood Settings
    And a volunteer "Ava Reed" with a Confirmed Assignment on a Shift next Saturday
    And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
    When "Ava Reed" posts to portwood/v1/messaging/newMyCalendarFeed twice
    Then the two feedPaths have different keys
    And a calendar app that asks PW_GuestCalendarFeedResource for the first link gets HTTP 404 with label key "PW_Error_Not_Found"
    And the second link answers ICS text with her shift

  @card:MSG-003 @api @op:Messaging.turnOffMyCalendarFeed @op:Messaging.renderCalendarFeed @guest @public @security
  Scenario: Turning off the calendar link stops it
    Given the default Portwood Settings
    And a volunteer "Ava Reed" with a private calendar link
    And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
    When "Ava Reed" posts to portwood/v1/messaging/turnOffMyCalendarFeed
    Then the answer is HTTP 200 with feedOn false
    And Contact "Ava Reed" has a blank Calendar Feed Digest and a blank Calendar Feed Made On
    And a calendar app that asks for her link gets HTTP 404 with label key "PW_Error_Not_Found"

  @card:MSG-003 @api @op:Messaging.newMyCalendarFeed @op:Messaging.renderCalendarFeed @guest @public @security
  Scenario: The calendar link answers only through the site's API path
    Given the default Portwood Settings
    And a volunteer "Ava Reed" with a Confirmed Assignment on a Shift next Saturday
    And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
    When "Ava Reed" posts to portwood/v1/messaging/newMyCalendarFeed
    Then a calendar app that asks the real portal site for the site's address, its API path, and that feedPath gets HTTP 200 text/calendar with her shift
    And asking the site for the same feedPath without the API path never answers feed data: no text/calendar and no shift

  @card:MSG-003 @api @op:Messaging.applyOneClick @public
  Scenario: Confirm, cancel, or unsubscribe from a single-use link in an email
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Ava Reed" has a Requested Assignment on Shift "Saturday Sort"
    And a reminder email to "Ava Reed" carries one-click Confirm, Cancel, and Unsubscribe links
    When the Confirm link's key is posted to portwood/v1/messaging/applyOneClick with no session:
      """json
      { "actionKey": "{Confirm key from Ava Reed's email}" }
      """
    Then the answer is HTTP 200 with a OneClickResult whose action is "Confirm" and done is true
    And "Ava Reed"'s Assignment on Shift "Saturday Sort" has Status "Confirmed"
    And the answer holds only action, done, and messageKey

  @card:MSG-003 @api @op:Messaging.applyOneClick @public
  Scenario: One-click links cancel and unsubscribe
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Ava Reed" has a Confirmed Assignment on Shift "Saturday Sort"
    And a reminder email to "Ava Reed" carries one-click links
    And these cases, each tried on its own:
      | action      | outcome                                                                                      |
      | Cancel      | "Ava Reed"'s Assignment on Shift "Saturday Sort" has Status "Cancelled" and a Cancelled On   |
      | Unsubscribe | Contact "Ava Reed" has News Email Opt-In unchecked and her Assignment is unchanged           |
    When the the case's action link's key is posted to portwood/v1/messaging/applyOneClick with no session
    Then the answer is HTTP 200 with a OneClickResult whose action is the case's action and done is true
    And the case's outcome

  @card:MSG-003 @api @op:Messaging.applyOneClick @public @negative
  Scenario: Apply one click is refused: This link was already used or has expired
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Ava Reed" already used the Cancel link from her reminder email
    When the same Cancel link's key is posted to portwood/v1/messaging/applyOneClick again
    Then the answer is HTTP 400 with label key "PW_Error_Msg_Link_Used"
    And nothing else changed on "Ava Reed"'s Assignment

  @card:MSG-003 @api @op:Messaging.applyOneClick @public @negative
  Scenario: A made-up one-click key changes nothing
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    When a random 64-character key is posted to portwood/v1/messaging/applyOneClick with no session
    Then the answer is HTTP 400 with label key "PW_Error_Msg_Link_Used"
    And no Assignment, Registration, or Contact changed

  @card:MSG-003 @api @op:Messaging.applyOneClick @public @negative
  Scenario: Apply one click is rate limited per email and IP
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And one-click links from one IP address were already tried up to the limit in this window
    When a one-click key is posted to portwood/v1/messaging/applyOneClick from that IP address
    Then the answer is HTTP 429 with label key "PW_Error_Rate_Limited"

  @card:MSG-003 @api @op:Messaging.renderCalendarFeed @public
  Scenario: The ICS text of one volunteer's upcoming shifts, served to calendar apps by feed key
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Ava Reed" has a Confirmed Assignment on Shift "Saturday Sort" and a Cancelled Assignment on another Shift
    And "Ava Reed" has a Requested Assignment on a Shift that ended yesterday
    And "Ben Ortiz" has a Confirmed Assignment on a third Shift
    And "Ava Reed" has a private calendar link
    When a calendar app requests "Ava Reed"'s feed from PW_GuestCalendarFeedResource with her feed key and no session
    Then the answer is ICS text with one VEVENT, for "Saturday Sort", with its start and end times
    And that VEVENT holds only a UID, DTSTART, DTEND, SUMMARY "Saturday Sort", and LOCATION with the location's name
    And the answer holds nothing about "Ben Ortiz", the cancelled shift, or the shift that ended

  @card:MSG-003 @api @op:Messaging.renderCalendarFeed @public @negative
  Scenario: Render calendar feed is refused for an unknown feed key
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    When a calendar app requests a feed from PW_GuestCalendarFeedResource with a random key of 43 base64url characters
    Then the answer is HTTP 404 with label key "PW_Error_Not_Found"
    And the miss counts toward that network's feed:miss:ip bucket

  @card:MSG-003 @api @op:Messaging.renderCalendarFeed @public @negative @security
  Scenario: A feed key of the wrong shape answers Not Found without looking anyone up
    Given the default Portwood Settings
    And these cases, each tried on its own:
      | key                                            |
      | an empty key                                   |
      | 42 base64url characters                        |
      | 44 base64url characters                        |
      | 43 characters with a "+" in them               |
      | a 64-character hex digest of a real Contact Id |
    When a calendar app requests a feed from PW_GuestCalendarFeedResource with the case's key
    Then the answer is HTTP 404 with label key "PW_Error_Not_Found"
    And no Contact was read, and the miss counts toward the network's feed:miss:ip bucket

  @card:MSG-003 @api @op:Messaging.renderCalendarFeed @public @negative @security
  Scenario: Guessing feed keys stops after 20 misses an hour from one network
    Given the default Portwood Settings
    And a volunteer "Ava Reed" with a private calendar link
    And a network that asked for 20 unknown feed keys in the last hour
    When that network asks for a 21st unknown key, and then for Ava's real link
    Then both answers are HTTP 429 with label key "PW_Error_Rate_Limited"

  @card:MSG-003 @api @op:Messaging.renderCalendarFeed @public @negative @security
  Scenario: An Inactive or Do Not Place volunteer's feed answers Not Found
    Given the default Portwood Settings
    And volunteers "Ava Reed" and "Ben Ortiz", each with a private calendar link and a Confirmed Assignment next Saturday
    And "Ava Reed" has Volunteer Status "Inactive" and "Ben Ortiz" has Volunteer Status "Do Not Place"
    When a calendar app asks PW_GuestCalendarFeedResource for each link
    Then both answers are HTTP 404 with label key "PW_Error_Not_Found", the same as an unknown key

  @card:MSG-003 @api @op:Messaging.renderCalendarFeed @public @security
  Scenario: Links made under the old calendar feed scheme stop once their digests are cleared
    Given a volunteer "Ava Reed" whose Calendar Feed Digest was made under the old scheme (an HMAC of her Contact Id), with a blank Calendar Feed Made On
    When the maintainer runs the one-time A47 clean-up after the new code is live
    Then Ava's Calendar Feed Digest is blank
    And a calendar app that asks for the old link gets HTTP 404 with label key "PW_Error_Not_Found"
    And a volunteer whose Calendar Feed Made On is set keeps their link

  @card:MSG-003 @api @op:Messaging.getMyCalendarFeed @op:Messaging.newMyCalendarFeed @op:Messaging.turnOffMyCalendarFeed @op:Messaging.getMyPreferences @op:Messaging.saveMyPreferences @guest @negative @security
  Scenario: Messaging preferences refuses a missing, expired, or forged session
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a volunteer "Ava Reed"
    And these cases, each tried on its own:
      | operation         | session                                                                   |
      | getMyPreferences  | no session                                                                |
      | getMyPreferences  | a blank session                                                           |
      | getMyPreferences  | a portal session with Sign-In Type "Magic Link" that expired 1 minute ago |
      | getMyPreferences  | a portal session with Sign-In Type "Magic Link" that was revoked          |
      | getMyPreferences  | a forged session key that matches no Portal Session                       |
      | saveMyPreferences | no session                                                                |
      | saveMyPreferences | a forged session key that matches no Portal Session                       |
      | saveMyPreferences | a portal session with Sign-In Type "Kiosk" (no self scope)                |
      | getMyCalendarFeed | no session                                                                |
      | getMyCalendarFeed | a portal session with Sign-In Type "Magic Link" that was revoked          |
      | newMyCalendarFeed | no session                                                                |
      | newMyCalendarFeed | a forged session key that matches no Portal Session                       |
      | newMyCalendarFeed | a portal session with Sign-In Type "Magic Link" that was revoked          |
      | newMyCalendarFeed | a portal session with Sign-In Type "Kiosk" (no self scope)                |
      | turnOffMyCalendarFeed | no session                                                            |
      | turnOffMyCalendarFeed | a forged session key that matches no Portal Session                   |
      | turnOffMyCalendarFeed | a portal session with Sign-In Type "Magic Link" that expired 1 minute ago |
    And "Ava Reed" has the case's session
    When the portal posts to portwood/v1/messaging/the case's operation with that session
    Then the answer is HTTP 401 with label key "PW_Error_Not_Authorized"
    And no query ran in the Messaging service

  # ---------------------------------------------------------------------------
  # MSG-004: Send a message to volunteers (Console wizard "send-message")
  # ---------------------------------------------------------------------------

  @card:MSG-004 @api @ui @op:Messaging.listPendingSends @op:Messaging.previewAudience @op:Messaging.sendMessage @op:Messaging.stopSend
  Scenario: A coordinator sends an email to everyone on Saturday shifts
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And Shifts "Saturday Sort" and "Saturday Pack" next Saturday with 12 Confirmed Assignments between them, each person with an email address
    And "Casey Coordinator" is signed in to the Console
    When "Casey Coordinator" opens the Console at "#/send-message", picks the people on Saturday shifts, writes the subject "Parking has moved" and a message, and clicks the blue Send button on the review step
    Then the screen says 12 messages will go out in 5 minutes and shows a red Stop sending button
    And a Bulk Send "Parking has moved" with Status "Scheduled" and Recipients 12 is saved

  @card:MSG-004 @api @ui @op:Messaging.listPendingSends @op:Messaging.previewAudience @op:Messaging.sendMessage @op:Messaging.stopSend
  Scenario: People who opted out are counted but not sent to
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And Shift "Saturday Sort" has Confirmed Assignments for 5 people, and 2 of them have Email Opt Out checked
    When "Casey Coordinator" picks Shift "Saturday Sort" as the audience in the wizard at "#/send-message" and goes on to the review step
    Then the review step says 3 people will get it and 2 opted out
    And after sending, Messages are logged for the 3 people only

  @card:MSG-004 @api @ui @op:Messaging.listPendingSends @op:Messaging.previewAudience @op:Messaging.sendMessage @op:Messaging.stopSend
  Scenario: A scheduled send can be stopped
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Casey Coordinator" sent "Parking has moved" through the wizard 1 minute ago
    When "Casey Coordinator" clicks the red Stop sending button for "Parking has moved"
    Then the screen says the send was stopped and it leaves the list of held sends
    And Bulk Send "Parking has moved" has Status "Stopped"

  @card:MSG-004 @ui @op:Messaging.sendMessage
  Scenario: The send message wizard reaches Send with required answers and the blue button only
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Casey Coordinator" is signed in to the Console
    When "Casey Coordinator" opens the Console at "#/send-message", answers only the required steps, and clicks only the blue button
    Then the wizard reaches Send and Messaging.sendMessage was called

  @card:MSG-004 @ui @op:Messaging.listPendingSends @op:Messaging.previewAudience @op:Messaging.sendMessage @op:Messaging.stopSend
  Scenario: Stop saves a message draft and reopening resumes it
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    When "Casey Coordinator" picks an audience at "#/send-message", writes a subject, clicks the red Stop button, and opens the wizard again
    Then the wizard resumes with the audience and subject kept
    And Back is a plain link, not a button

  @card:MSG-004 @ui @op:Messaging.previewAudience @op:Messaging.sendMessage @op:Messaging.stopSend @negative
  Scenario: The send message wizard shows refusals in plain words
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And these cases, each tried on its own:
      | operation       | labelKey                      | message                                                 |
      | previewAudience | PW_Error_Validation           | Something needs a fix. Check the answers marked in red. |
      | sendMessage     | PW_Error_Msg_No_Recipients    | Nobody in that group can get email right now.           |
      | sendMessage     | PW_Error_Msg_Empty_Message    | Add a subject and a message.                            |
      | stopSend        | PW_Error_Not_Found            | We couldn't find that. It may have been removed.        |
      | stopSend        | PW_Error_Msg_Too_Late_To_Stop | Those messages already went out.                        |
    And Messaging.the case's operation is set to fail with the case's labelKey
    When "Casey Coordinator" goes through the send message wizard until it calls the case's operation
    Then the step shows the case's message

  @card:MSG-004 @ui @op:Messaging.listPendingSends @op:Messaging.previewAudience @op:Messaging.sendMessage @op:Messaging.stopSend @bulk @a11y
  Scenario: The held sends list stays usable with 200 sends
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And listPendingSends returns 200 PendingSends
    When "Casey Coordinator" opens the held sends list at "#/send-message"
    Then the list is paged, sorted by send time, and every row is reachable by keyboard

  @card:MSG-004 @ui @op:Messaging.listPendingSends @op:Messaging.previewAudience @op:Messaging.sendMessage @op:Messaging.stopSend @a11y
  Scenario: The send message wizard works by keyboard only
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    When "Casey Coordinator" opens the Console at "#/send-message" and uses only the keyboard
    Then every control is reachable with visible focus
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------
  # MSG-005: Answer volunteer replies (Console screen "inbox")
  # ---------------------------------------------------------------------------

  @card:MSG-005 @api @ui @op:Messaging.listThreads @op:Messaging.replyToVolunteer
  Scenario: A coordinator answers a reply and the thread is marked read
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Ava Reed" sent an Inbound Message "Can I bring my son?" that nobody has read
    And "Casey Coordinator" is signed in to the Console
    When "Casey Coordinator" opens the Console at "#/inbox", opens the thread with "Ava Reed", types "Yes, if he is 12 or older.", and clicks the blue Send button
    Then the reply shows at the bottom of the thread and the thread no longer shows as unread
    And the Inbound Message has Status "Read" and a Read At
    And an Outbound Message to "Ava Reed" with Body "Yes, if he is 12 or older." is logged

  @card:MSG-005 @api @ui @op:Messaging.listThreads @op:Messaging.replyToVolunteer
  Scenario: A reply to an opted-out person is still allowed
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Cy Lane" has Email Opt Out checked and sent an Inbound Message "Please call me"
    When "Casey Coordinator" replies "I will call you today." to "Cy Lane" at "#/inbox"
    Then the reply is sent and an Outbound Message to "Cy Lane" is logged

  @card:MSG-005 @ui @op:Messaging.listThreads @op:Messaging.replyToVolunteer
  Scenario: Threads show the newest first
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Ben Ortiz" wrote 2 days ago, "Ava Reed" wrote 1 hour ago, and "Cy Lane" wrote yesterday
    When "Casey Coordinator" opens the Console at "#/inbox"
    Then the threads are listed as "Ava Reed", "Cy Lane", "Ben Ortiz"

  @card:MSG-005 @ui @op:Messaging.listThreads @op:Messaging.replyToVolunteer @negative
  Scenario: The inbox shows refusals in plain words
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And these cases, each tried on its own:
      | operation        | labelKey                 | message                                                                  |
      | listThreads      | PW_Error_Validation      | Something needs a fix. Check the answers marked in red.                  |
      | replyToVolunteer | PW_Error_Msg_Daily_Limit | Salesforce's daily email limit is reached. The rest will send tomorrow. |
    And Messaging.the case's operation is set to fail with the case's labelKey
    When "Casey Coordinator" uses the inbox at "#/inbox" until it calls the case's operation
    Then the screen shows the case's message

  @card:MSG-005 @ui @op:Messaging.listThreads @op:Messaging.replyToVolunteer @bulk @a11y
  Scenario: The inbox stays usable with 200 threads
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And listThreads returns 200 ThreadViews
    When "Casey Coordinator" opens the Console at "#/inbox"
    Then the list is paged, newest first, and every thread is reachable by keyboard

  @card:MSG-005 @ui @op:Messaging.listThreads @op:Messaging.replyToVolunteer @a11y
  Scenario: The inbox works by keyboard only
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    When "Casey Coordinator" opens the Console at "#/inbox" and uses only the keyboard
    Then every control is reachable with visible focus
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------
  # MSG-006: Read messages and choose how we reach you (portal page "my-messages")
  # ---------------------------------------------------------------------------

  @card:MSG-006 @api @ui @op:Messaging.applyOneClick @op:Messaging.getMyPreferences @op:Messaging.listMyMessages @op:Messaging.replyAsVolunteer @op:Messaging.saveMyPreferences @guest
  Scenario: A volunteer replies to a coordinator
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Casey Coordinator" sent "Ava Reed" the message "Can you lead next week?"
    And "Ava Reed" is signed in to the portal by magic link
    When "Ava Reed" opens the portal at "#/my-messages", types "Yes, I can." under the coordinator's message, and clicks the blue Send button
    Then the reply shows in the conversation
    And an Inbound Message from "Ava Reed" with Body "Yes, I can." is logged and shows as unread on the Console inbox

  @card:MSG-006 @api @ui @op:Messaging.applyOneClick @op:Messaging.getMyPreferences @op:Messaging.listMyMessages @op:Messaging.replyAsVolunteer @op:Messaging.saveMyPreferences @guest
  Scenario: A volunteer chooses to read news in the portal only
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Ava Reed" has News Email Opt-In checked
    And "Ava Reed" is signed in to the portal by magic link
    When "Ava Reed" opens the preferences on "#/my-messages", chooses to hear from the org in the portal only, and clicks the blue Save button
    Then the page offers no text message setting, because Portwood sends no texts
    And the saved preferences have preferredChannel "Portal Only" and Contact "Ava Reed" has Preferred Channel (PW_Preferred_Channel__c) "Portal Only"

  @card:MSG-006 @api @ui @op:Messaging.applyOneClick @op:Messaging.getMyPreferences @op:Messaging.listMyMessages @op:Messaging.replyAsVolunteer @op:Messaging.saveMyPreferences @public @negative
  Scenario: A one-click Unsubscribe link works once
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Ava Reed" has News Email Opt-In checked and got a news email with a one-click Unsubscribe link
    When "Ava Reed" opens the Unsubscribe link in the portal with no session, and then opens it again
    Then the first visit says she will get no more of these emails and Contact "Ava Reed" has News Email Opt-In unchecked
    And the second visit shows "This link was already used or has expired."

  @card:MSG-006 @ui @op:Messaging.applyOneClick @op:Messaging.listMyMessages @op:Messaging.replyAsVolunteer @op:Messaging.saveMyPreferences @guest @negative @security
  Scenario: The my messages page shows refusals in plain words
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Ava Reed" is signed in to the portal by magic link
    And these cases, each tried on its own:
      | operation         | labelKey                | message                                                            |
      | listMyMessages    | PW_Error_Not_Authorized | You can't do that. Sign in again, or ask a coordinator for access. |
      | saveMyPreferences | PW_Error_Validation     | Something needs a fix. Check the answers marked in red.            |
      | replyAsVolunteer  | PW_Error_Rate_Limited   | Too many tries. Wait a few minutes, then try again.                |
      | applyOneClick     | PW_Error_Msg_Link_Used  | This link was already used or has expired.                         |
    And Messaging.the case's operation is set to fail with the case's labelKey
    When "Ava Reed" uses "#/my-messages" until it calls the case's operation
    Then the step shows the case's message

  @card:MSG-006 @ui @op:Messaging.applyOneClick @op:Messaging.getMyPreferences @op:Messaging.listMyMessages @op:Messaging.replyAsVolunteer @op:Messaging.saveMyPreferences @guest
  Scenario: The my messages page sends a signed-out person to Sign in
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And nobody is signed in to the portal
    When the visitor opens the portal at "#/my-messages"
    Then the page shows Sign in
    And no signed-in operation was called

  @card:MSG-006 @ui @op:Messaging.applyOneClick @op:Messaging.getMyPreferences @op:Messaging.listMyMessages @op:Messaging.replyAsVolunteer @op:Messaging.saveMyPreferences @guest @security
  Scenario: A 401 answer on the my messages page clears the session
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Ava Reed" is signed in to the portal by magic link
    And her Portal Session is revoked
    When "Ava Reed" opens the portal at "#/my-messages"
    Then the stored session is cleared and the page shows Sign in
    And the session key appeared only in POST bodies, never in a URL or a log line

  @card:MSG-006 @ui @op:Messaging.applyOneClick @op:Messaging.getMyPreferences @op:Messaging.listMyMessages @op:Messaging.replyAsVolunteer @op:Messaging.saveMyPreferences @public
  Scenario: A one-click link sends no session field
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Ava Reed" is signed in to the portal by magic link
    When "Ava Reed" opens a one-click Confirm link from her email
    Then the request to applyOneClick holds only the actionKey and no session field

  @card:MSG-006 @ui @op:Messaging.applyOneClick @op:Messaging.getMyPreferences @op:Messaging.listMyMessages @op:Messaging.replyAsVolunteer @op:Messaging.saveMyPreferences @guest @a11y
  Scenario: The my messages page works on a small screen and by keyboard
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And "Ava Reed" is signed in to the portal by magic link
    When "Ava Reed" opens "#/my-messages" at 320 px wide with the browser zoomed to 200% and uses only the keyboard
    Then every control is reachable with visible focus and nothing is cut off
    And axe finds no WCAG 2.1 AA violations

  @card:MSG-006 @ui @op:Messaging.applyOneClick @op:Messaging.getMyPreferences @op:Messaging.listMyMessages @op:Messaging.replyAsVolunteer @op:Messaging.saveMyPreferences @guest @bulk @a11y
  Scenario: The conversation stays usable with 200 messages
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And listMyMessages returns 200 MessageViews
    And "Ava Reed" is signed in to the portal by magic link
    When "Ava Reed" opens the portal at "#/my-messages"
    Then the conversation is paged, newest at the bottom, and every message is reachable by keyboard

  # ---------------------------------------------------------------------------------------------
  # MSG-009 Email greeting and footer labels
  # ---------------------------------------------------------------------------------------------

  @card:MSG-009 @api @op:Messaging.sendTemplated @system
  Scenario: Every email has a greeting and a footer in the person's language
    Given volunteers "Ava Reed" with Preferred Language "en_US" and "Eva Ruiz" with Preferred Language "es"
    When the system sends PW_Shift_Reminder to both
    Then Ava's email starts with the English greeting with "Ava" and ends with the English footer and its unsubscribe link
    And Eva's email has the Spanish greeting and footer
    And no greeting or footer text is written in Apex; each comes from a custom label

  # ---------------------------------------------------------------------------------------------
  # MSG-011 Messaging service: one-click links in reminders (A21)
  # ---------------------------------------------------------------------------------------------

  @card:MSG-011 @api @op:Messaging.sendReminders @system
  Scenario: A shift reminder carries one-click Confirm and Cancel links
    Given a Confirmed Assignment for "Ana Ruiz" on a Shift "Saturday Sort" whose reminder time has come
    When the reminder job runs
    Then Ana gets a PW_Shift_Reminder email with a confirmLink and a cancelLink
    And her reminder's Message has a Link Digest and Link Expires On the shift's start
    And the Message body shows "(hidden for security)" in place of both links

  @card:MSG-011 @api @op:Messaging.applyOneClick @op:Assignment.cancelAssignments @public
  Scenario: A one-click Cancel from a reminder hands the spot to the waitlist
    Given Ana's reminder for the full Shift "Saturday Sort" and "Ben Cole" first on its waitlist
    When someone opens the reminder's cancelLink
    Then Ana's Assignment has Status "Cancelled" and she gets the usual cancel notice
    And Ben's Assignment becomes "Confirmed" through Waitlist.promoteNext
    And opening the same link again answers "PW_Error_Msg_Link_Used"

  @card:MSG-011 @api @op:Messaging.applyOneClick @public @negative @security
  Scenario: A forged or expired one-click Cancel key cancels nothing
    Given Ana's reminder for the Shift "Saturday Sort", whose cancelLink has expired, and "Ben Cole" first on its waitlist
    When someone posts the expired key, then a forged key one character different from a live one, to portwood/v1/messaging/applyOneClick with no session
    Then both answers are HTTP 400 with label key "PW_Error_Msg_Link_Used"
    And Ana's Assignment is still "Confirmed", Ben is still on the waitlist, and no cancel notice is queued
    And PW_AssignmentSystem.cancelAsSystem was never called

  # ---------------------------------------------------------------------------------------------
  # MSG-012 A calendar file on a templated email (A23)
  # ---------------------------------------------------------------------------------------------

  @card:MSG-012 @api @op:Messaging.sendTemplated @system
  Scenario: An interview email carries a calendar file
    Given "Ana Ruiz" has an email address
    When Screening asks Messaging to send PW_Interview_Booked to Ana with a calendar invite for next Tuesday 10:00 for 30 minutes at "Main Office, Room 2"
      """
      calendarInvite: { eventKey: "<Ana's Screening Progress Id>", title: "Interview", startsAt: "<next Tuesday 10:00>", durationMinutes: 30, place: "Main Office, Room 2" }
      """
    Then the email has invite.ics attached, one event from 10:00 to 10:30 with UID from the eventKey
    And booking a new time with the same eventKey sends an event with the same UID

  @card:MSG-012 @api @op:Messaging.sendTemplated @system
  Scenario: A send with a calendar file in quiet hours goes now
    Given it is quiet hours for "Ana Ruiz"
    When Screening asks Messaging to send PW_Interview_Booked to Ana with a calendar invite
    Then the email goes now with its calendar file and is not held

  @card:MSG-012 @api @op:Messaging.sendTemplated @bulk
  Scenario: Send 200 emails with calendar files in one call
    Given 200 volunteers with email addresses
    When one sendTemplated call sends each of them an email with a calendar invite
    Then each email has its own invite.ics and the call stays within its budget

  # ---------------------------------------------------------------------------------------------
  # MSG-013 Urgent mail only through sendUrgent (A29, RT-18)
  # ---------------------------------------------------------------------------------------------

  @card:MSG-013 @api @op:Messaging.sendTemplated @system @security
  Scenario: Urgent mail goes only through sendUrgent
    Given a volunteer "Ava Reed" with Email "ava@example.org" and Email Opt Out checked
    When the system calls Messaging.sendTemplated with a PW_Address_Changed send to Ava
    Then that row fails with "PW_Error_Validation" and no Message is logged for it
    And PW_MessagingSendsService.sendUrgent with the same send succeeds, and the email is handed to Salesforce now
    And sendUrgent with a PW_Thank_You send fails that row with "PW_Error_Validation"
    And npm run scan fails with PW_UrgentMailOnlyFromIdentity for a call to sendUrgent outside force-app/core/identity

  @card:MSG-014 @api @guest @security
  Scenario: A regression script signs in through the real sign-in email
    Given a scratch org with force-app/scratch-only deployed and the scratch mailbox on
    And a volunteer "Ava Reed" with an email address
    When a script calls PortalIdentity.requestSignIn for Ava's address as the site guest
    Then the sign-in email is saved in the scratch mailbox, and the org's daily email count does not change
    When the script takes that mail and trades its link through PortalIdentity.exchangeLink
    Then portwood/v1 calls made with the session act for "Ava Reed" only
    And the mail is deleted, and no code, link, or mail body appears in the report or the console

  @card:MSG-014 @api @security
  Scenario: Only a scratch org with the mailbox on keeps Portwood email from going out
    Given the scratch mailbox is off
    When Portwood sends a sign-in email
    Then it goes out through Salesforce email, and nothing is saved in the scratch mailbox
    And no file under force-app/core or force-app/portal calls Messaging.sendEmail except PW_EmailOutlet
    And no packaged folder holds PW_ScratchMailbox, PW_Scratch_Mail__c, or PW_Scratch_Mailbox__c

  @card:MSG-015 @api @security
  Scenario: Every Portwood email goes from the Sender Address
    Given Sender Address in Portwood Settings is the verified organization-wide address "volunteer@example.org"
    When a volunteer asks for a sign-in email, a held email is released, and a coordinator replies to a volunteer
    Then each email goes from "volunteer@example.org"
    And with Sender Address blank the same emails go from the Salesforce default

  @card:MSG-015 @api
  Scenario: A Sender Address that is no longer set up still sends, and says so once a day
    Given Sender Address is "old@example.org", which is no longer an organization-wide address
    When two sign-in emails are sent the same day
    Then both go from the Salesforce default
    And PW_ErrorLog has one warning about Sender Address, with no recipient, subject, or body

  @card:MSG-015 @api
  Scenario: A send that fails after the save is logged once and shows on the Message
    Given 200 Queued Messages, 3 of them to addresses Salesforce refuses
    When the held-send job releases them
    Then 197 Messages are Sent and 3 are Failed with Error Detail
    And PW_ErrorLog has one entry with the count and Salesforce's status codes
    And when the job's work throws an unexpected error, its Messages are Failed with Error Detail and logged once, not left Queued
