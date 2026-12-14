// Regression script for MSG-003 (API, through the Apex REST resources): Messaging service: preferences.
// Skeleton written by tools/generators/regression from the @card:MSG-003 scenarios in
// score/acceptance/msg.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('MSG-003 Messaging service: preferences', () => {
    test.fixme("The signed-in volunteer's notification preferences @card:MSG-003", { tag: '@api' }, async () => {
        // Tags: @card:MSG-003 @api @op:Messaging.getMyPreferences @guest
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with News Email Opt-In checked and Preferred Language "es"
        // And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
        // When "Ava Reed" posts to portwood/v1/messaging/getMyPreferences
        // Then the answer is HTTP 200 with NotificationPreferences whose emailOptIn is true and preferredLanguage is "es"
    });

    test.fixme(
        'Get my preferences stays in budget with 200 other volunteers in the org @card:MSG-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:MSG-003 @api @op:Messaging.getMyPreferences @guest @bulk
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And 200 other volunteers with Messages and preferences
            // And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
            // When "Ava Reed" posts to portwood/v1/messaging/getMyPreferences
            // Then the answer holds only "Ava Reed"'s preferences
            // And the call uses at most 1 SOQL query, 0 DML statements, and 200 ms of CPU
        }
    );

    test.fixme("Save the signed-in volunteer's notification preferences @card:MSG-003", { tag: '@api' }, async () => {
        // Tags: @card:MSG-003 @api @op:Messaging.saveMyPreferences @guest
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with News Email Opt-In checked and Preferred Language "en_US"
        // And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
        // When "Ava Reed" posts to portwood/v1/messaging/saveMyPreferences with:
        //   """json
        //   {
        //     "preferences": {
        //       "emailOptIn": false,
        //       "remindersOn": true,
        //       "preferredChannel": "Email",
        //       "preferredLanguage": "es",
        //       "quietHoursStart": 22,
        //       "quietHoursEnd": 7,
        //       "reminderLeadHours": 24
        //     }
        //   }
        //   """
        // Then the answer is HTTP 200 with the saved NotificationPreferences
        // And Contact "Ava Reed" has News Email Opt-In (PW_Email_Opt_In__c) unchecked and Preferred Language (PW_Preferred_Language__c) "es"
        // And Contact "Ava Reed" has Quiet Hours Start (PW_Quiet_Start_Hour__c) 22, Quiet Hours End (PW_Quiet_End_Hour__c) 7, and First Reminder (PW_Reminder_Lead_Hours__c) 24
    });

    test.fixme('Save my preferences is refused for bad answers @card:MSG-003', { tag: '@api' }, async () => {
        // Tags: @card:MSG-003 @api @op:Messaging.saveMyPreferences @guest @negative
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
        // And these cases, each tried on its own:
        //   | bad answer                         |
        //   | preferredLanguage "klingon"        |
        //   | preferredChannel "Text Message"    |
        //   | quietHoursStart 25                 |
        //   | reminderLeadHours 0                |
        // When "Ava Reed" posts to portwood/v1/messaging/saveMyPreferences with the case's bad answer
        // Then the answer is HTTP 400 with label key "PW_Error_Validation"
        // And Contact "Ava Reed" is unchanged
    });

    test.fixme('Save my preferences changes only the signed-in volunteer @card:MSG-003', { tag: '@api' }, async () => {
        // Tags: @card:MSG-003 @api @op:Messaging.saveMyPreferences @guest @negative
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And volunteers "Ava Reed" and "Ben Ortiz", both with News Email Opt-In checked
        // And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
        // When "Ava Reed" posts to portwood/v1/messaging/saveMyPreferences with emailOptIn false and an extra field "contactId" set to "Ben Ortiz"
        // Then the answer is HTTP 400 or 401 and "Ben Ortiz" still has News Email Opt-In checked
    });

    test.fixme(
        'Confirm, cancel, or unsubscribe from a single-use link in an email @card:MSG-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:MSG-003 @api @op:Messaging.applyOneClick @public
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And "Ava Reed" has a Requested Assignment on Shift "Saturday Sort"
            // And a reminder email to "Ava Reed" carries one-click Confirm, Cancel, and Unsubscribe links
            // When the Confirm link's key is posted to portwood/v1/messaging/applyOneClick with no session:
            //   """json
            //   { "actionKey": "{Confirm key from Ava Reed's email}" }
            //   """
            // Then the answer is HTTP 200 with a OneClickResult whose action is "Confirm" and done is true
            // And "Ava Reed"'s Assignment on Shift "Saturday Sort" has Status "Confirmed"
            // And the answer holds only action, done, and messageKey
        }
    );

    test.fixme('One-click links cancel and unsubscribe @card:MSG-003', { tag: '@api' }, async () => {
        // Tags: @card:MSG-003 @api @op:Messaging.applyOneClick @public
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And "Ava Reed" has a Confirmed Assignment on Shift "Saturday Sort"
        // And a reminder email to "Ava Reed" carries one-click links
        // And these cases, each tried on its own:
        //   | action      | outcome                                                                                      |
        //   | Cancel      | "Ava Reed"'s Assignment on Shift "Saturday Sort" has Status "Cancelled" and a Cancelled On   |
        //   | Unsubscribe | Contact "Ava Reed" has News Email Opt-In unchecked and her Assignment is unchanged           |
        // When the the case's action link's key is posted to portwood/v1/messaging/applyOneClick with no session
        // Then the answer is HTTP 200 with a OneClickResult whose action is the case's action and done is true
        // And the case's outcome
    });

    test.fixme(
        'Apply one click is refused: This link was already used or has expired @card:MSG-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:MSG-003 @api @op:Messaging.applyOneClick @public @negative
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And "Ava Reed" already used the Cancel link from her reminder email
            // When the same Cancel link's key is posted to portwood/v1/messaging/applyOneClick again
            // Then the answer is HTTP 400 with label key "PW_Error_Msg_Link_Used"
            // And nothing else changed on "Ava Reed"'s Assignment
        }
    );

    test.fixme('A made-up one-click key changes nothing @card:MSG-003', { tag: '@api' }, async () => {
        // Tags: @card:MSG-003 @api @op:Messaging.applyOneClick @public @negative
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // When a random 64-character key is posted to portwood/v1/messaging/applyOneClick with no session
        // Then the answer is HTTP 400 with label key "PW_Error_Msg_Link_Used"
        // And no Assignment, Registration, or Contact changed
    });

    test.fixme('Apply one click is rate limited per email and IP @card:MSG-003', { tag: '@api' }, async () => {
        // Tags: @card:MSG-003 @api @op:Messaging.applyOneClick @public @negative
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And one-click links from one IP address were already tried up to the limit in this window
        // When a one-click key is posted to portwood/v1/messaging/applyOneClick from that IP address
        // Then the answer is HTTP 429 with label key "PW_Error_Rate_Limited"
    });

    test.fixme(
        "The ICS text of one volunteer's upcoming shifts, served to calendar apps by feed key @card:MSG-003",
        { tag: '@api' },
        async () => {
            // Tags: @card:MSG-003 @api @op:Messaging.renderCalendarFeed @public
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And "Ava Reed" has a Confirmed Assignment on Shift "Saturday Sort" and a Cancelled Assignment on another Shift
            // And "Ben Ortiz" has a Confirmed Assignment on a third Shift
            // And "Ava Reed" has a private calendar link
            // When a calendar app requests "Ava Reed"'s feed from PW_GuestCalendarFeedResource with her feed key and no session
            // Then the answer is ICS text with one VEVENT, for "Saturday Sort", with its start and end times
            // And the answer holds nothing about "Ben Ortiz" or the cancelled shift
        }
    );

    test.fixme('Render calendar feed is refused for an unknown feed key @card:MSG-003', { tag: '@api' }, async () => {
        // Tags: @card:MSG-003 @api @op:Messaging.renderCalendarFeed @public @negative
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // When a calendar app requests a feed from PW_GuestCalendarFeedResource with a random feed key
        // Then the answer is HTTP 404 with label key "PW_Error_Not_Found"
    });

    test.fixme(
        'Messaging preferences refuses a missing, expired, or forged session @card:MSG-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:MSG-003 @api @op:Messaging.getMyCalendarFeed @op:Messaging.getMyPreferences @op:Messaging.saveMyPreferences @guest @negative @security
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Shift "Saturday Sort" for Role "Sorter" next Saturday from 09:00 to 12:00 with People Needed 20
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a volunteer "Ava Reed"
            // And these cases, each tried on its own:
            //   | operation         | session                                                                   |
            //   | getMyPreferences  | no session                                                                |
            //   | getMyPreferences  | a blank session                                                           |
            //   | getMyPreferences  | a portal session with Sign-In Type "Magic Link" that expired 1 minute ago |
            //   | getMyPreferences  | a portal session with Sign-In Type "Magic Link" that was revoked          |
            //   | getMyPreferences  | a forged session key that matches no Portal Session                       |
            //   | saveMyPreferences | no session                                                                |
            //   | saveMyPreferences | a forged session key that matches no Portal Session                       |
            //   | saveMyPreferences | a portal session with Sign-In Type "Kiosk" (no self scope)                |
            //   | getMyCalendarFeed | no session                                                                |
            //   | getMyCalendarFeed | a portal session with Sign-In Type "Magic Link" that was revoked          |
            // And "Ava Reed" has the case's session
            // When the portal posts to portwood/v1/messaging/the case's operation with that session
            // Then the answer is HTTP 401 with label key "PW_Error_Not_Authorized"
            // And no query ran in the Messaging service
        }
    );

    test.fixme(
        'A volunteer turns on a private calendar link and sees it only once @card:MSG-003',
        { tag: '@api' },
        async () => {
            // Given the default Portwood Settings
            // And a volunteer "Ava Reed" with a blank Calendar Feed Digest
            // And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
            // When "Ava Reed" posts to portwood/v1/messaging/newMyCalendarFeed
            // Then the answer is HTTP 200 with feedOn true, createdOn today, and a feedUrl whose key is 43 base64url characters
            // And Contact "Ava Reed" has a Calendar Feed Digest that is the SHA-256 of that key, not the key itself, and Calendar Feed Made On today
            // When "Ava Reed" posts to portwood/v1/messaging/getMyCalendarFeed
            // Then the answer is HTTP 200 with feedOn true, createdOn today, and feedUrl null
            // And that call saved nothing
        }
    );

    test.fixme('A new calendar link stops the old one @card:MSG-003', { tag: '@api' }, async () => {
        // Given the default Portwood Settings
        // And a volunteer "Ava Reed" with a Confirmed Assignment on a Shift next Saturday
        // And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
        // When "Ava Reed" posts to portwood/v1/messaging/newMyCalendarFeed twice
        // Then the two feedUrls have different keys
        // And a calendar app that asks PW_GuestCalendarFeedResource for the first link gets HTTP 404 with label key "PW_Error_Not_Found"
        // And the second link answers ICS text with her shift
    });

    test.fixme('Turning off the calendar link stops it @card:MSG-003', { tag: '@api' }, async () => {
        // Given the default Portwood Settings
        // And a volunteer "Ava Reed" with a private calendar link
        // And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
        // When "Ava Reed" posts to portwood/v1/messaging/turnOffMyCalendarFeed
        // Then the answer is HTTP 200 with feedOn false
        // And Contact "Ava Reed" has a blank Calendar Feed Digest and a blank Calendar Feed Made On
        // And a calendar app that asks for her link gets HTTP 404 with label key "PW_Error_Not_Found"
    });

    test.fixme(
        'A feed key of the wrong shape answers Not Found without looking anyone up @card:MSG-003',
        { tag: '@api' },
        async () => {
            // Given the default Portwood Settings
            // And these cases, each tried on its own:
            //   | key                                            |
            //   | an empty key                                   |
            //   | 42 base64url characters                        |
            //   | 44 base64url characters                        |
            //   | 43 characters with a "+" in them               |
            //   | a 64-character hex digest of a real Contact Id |
            // When a calendar app requests a feed from PW_GuestCalendarFeedResource with the case's key
            // Then the answer is HTTP 404 with label key "PW_Error_Not_Found"
            // And no Contact was read, and the miss counts toward the network's feed:miss:ip bucket
        }
    );

    test.fixme(
        'Guessing feed keys stops after 20 misses an hour from one network @card:MSG-003',
        { tag: '@api' },
        async () => {
            // Given the default Portwood Settings
            // And a volunteer "Ava Reed" with a private calendar link
            // And a network that asked for 20 unknown feed keys in the last hour
            // When that network asks for a 21st unknown key, and then for Ava's real link
            // Then both answers are HTTP 429 with label key "PW_Error_Rate_Limited"
        }
    );

    test.fixme(
        "An Inactive or Do Not Place volunteer's feed answers Not Found @card:MSG-003",
        { tag: '@api' },
        async () => {
            // Given the default Portwood Settings
            // And volunteers "Ava Reed" and "Ben Ortiz", each with a private calendar link and a Confirmed Assignment next Saturday
            // And "Ava Reed" has Volunteer Status "Inactive" and "Ben Ortiz" has Volunteer Status "Do Not Place"
            // When a calendar app asks PW_GuestCalendarFeedResource for each link
            // Then both answers are HTTP 404 with label key "PW_Error_Not_Found", the same as an unknown key
        }
    );

    test.fixme(
        'Links made under the old calendar feed scheme stop once their digests are cleared @card:MSG-003',
        { tag: '@api' },
        async () => {
            // Given a volunteer "Ava Reed" whose Calendar Feed Digest was made under the old scheme (an HMAC of her Contact Id), with a blank Calendar Feed Made On
            // When the maintainer runs the one-time A47 clean-up after the new code is live
            // Then Ava's Calendar Feed Digest is blank
            // And a calendar app that asks for the old link gets HTTP 404 with label key "PW_Error_Not_Found"
            // And a volunteer whose Calendar Feed Made On is set keeps their link
        }
    );

    test.fixme(
        "The calendar link answers only through the site's API path @card:MSG-003",
        { tag: '@api' },
        async () => {
            // Given the default Portwood Settings
            // And a volunteer "Ava Reed" with a Confirmed Assignment on a Shift next Saturday
            // And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
            // When "Ava Reed" posts to portwood/v1/messaging/newMyCalendarFeed
            // Then a calendar app that asks the real portal site for the site's address, its API path, and that feedPath gets HTTP 200 text/calendar with her shift
            // And asking the site for the same feedPath without the API path never answers feed data: no text/calendar and no shift
        }
    );
});
