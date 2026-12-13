// Regression script for MSG-012 (API, through the Apex REST resources): Messaging service: a calendar file on a templated email.
// Skeleton written by tools/generators/regression from the @card:MSG-012 scenarios in
// score/acceptance/msg.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('MSG-012 Messaging service: a calendar file on a templated email', () => {
    test.fixme('An interview email carries a calendar file @card:MSG-012', { tag: '@api' }, async () => {
        // Tags: @card:MSG-012 @api @op:Messaging.sendTemplated @system
        // Given "Ana Ruiz" has an email address
        // When Screening asks Messaging to send PW_Interview_Booked to Ana with a calendar invite for next Tuesday 10:00 for 30 minutes at "Main Office, Room 2"
        //   """
        //   calendarInvite: { eventKey: "<Ana's Screening Progress Id>", title: "Interview", startsAt: "<next Tuesday 10:00>", durationMinutes: 30, place: "Main Office, Room 2" }
        //   """
        // Then the email has invite.ics attached, one event from 10:00 to 10:30 with UID from the eventKey
        // And booking a new time with the same eventKey sends an event with the same UID
    });

    test.fixme('A send with a calendar file in quiet hours goes now @card:MSG-012', { tag: '@api' }, async () => {
        // Tags: @card:MSG-012 @api @op:Messaging.sendTemplated @system
        // Given it is quiet hours for "Ana Ruiz"
        // When Screening asks Messaging to send PW_Interview_Booked to Ana with a calendar invite
        // Then the email goes now with its calendar file and is not held
    });

    test.fixme('Send 200 emails with calendar files in one call @card:MSG-012', { tag: '@api' }, async () => {
        // Tags: @card:MSG-012 @api @op:Messaging.sendTemplated @bulk
        // Given 200 volunteers with email addresses
        // When one sendTemplated call sends each of them an email with a calendar invite
        // Then each email has its own invite.ics and the call stays within its budget
    });
});
