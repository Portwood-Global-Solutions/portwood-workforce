// Regression script for RET-003 (UI, through the screens): Keep volunteers coming back.
// Skeleton written by tools/generators/regression from the @card:RET-003 scenarios in
// score/acceptance/ret.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('RET-003 Keep volunteers coming back', () => {
    test.fixme('A coordinator sees people with no shift in 60 days @card:RET-003', { tag: '@ui' }, async () => {
        // Tags: @card:RET-003 @api @ui @op:Retention.listAtRiskVolunteers
        // Given a coordinator has the Console open on Retention
        //   """
        //   {{org}}/lightning/n/PW_Console#/retention
        //   """
        // And a volunteer "Ana Ruiz" with Lapse Risk "High" and Last Shift Date 61 days ago
        // And a volunteer "Ben Cole" with Lapse Risk "Medium", Last Shift Date 20 days ago, and 4 No-Shows
        // And a volunteer "Cara Diaz" with Lapse Risk "Low" and Last Shift Date 5 days ago
        // When the coordinator opens the At risk list
        // Then the list shows Ana with the reason "No shift in 60 days" and Ben with the reason "Many no-shows"
        // And Cara is not on the list
    });

    test.fixme('A nudge goes only to people who allow messages @card:RET-003', { tag: '@ui' }, async () => {
        // Tags: @card:RET-003 @api @ui @op:Retention.sendNudges
        // Given a coordinator has the Console open on Retention
        // And at-risk volunteers "Ana Ruiz", "Ben Cole", and "Cara Diaz" who allow messages
        // And an at-risk volunteer "Dev Shah" who opted out of email
        // When the coordinator checks Ana, Ben, Cara, and Dev, clicks Send nudge, picks "We miss you", and confirms
        // Then the screen says the nudge went to 3 people and 1 was skipped because they do not get email
        // And a "We miss you" email (PW_We_Miss_You) is queued for Ana, Ben, and Cara
        // And no email is queued for Dev
    });

    test.fixme('A nudged person shows when they were nudged @card:RET-003', { tag: '@ui' }, async () => {
        // Tags: @card:RET-003 @api @ui @op:Retention.listAtRiskVolunteers @op:Retention.sendNudges
        // Given a coordinator has the Console open on Retention
        // And an at-risk volunteer "Ana Ruiz" who allows messages
        // And the coordinator sent Ana the "We miss you" nudge today
        // When the coordinator reloads the At risk list
        // Then Ana's row shows she was nudged today
        //   """
        //   Contact.PW_Last_Nudged_On__c = now; VolunteerRisk.lastNudgedOn = today
        //   """
    });

    test.fixme('A nudge to people who cannot get email says so @card:RET-003', { tag: '@ui' }, async () => {
        // Tags: @card:RET-003 @api @ui @op:Retention.sendNudges @negative
        // Given a coordinator has the Console open on Retention
        // And an at-risk volunteer "Dev Shah" who opted out of email
        // When the coordinator checks Dev, clicks Send nudge, picks "We miss you", and confirms
        // Then the step shows the message for "PW_Error_Msg_No_Recipients"
        // And no email is queued
    });

    test.fixme('A nudge to more than 200 people says to pick fewer @card:RET-003', { tag: '@ui' }, async () => {
        // Tags: @card:RET-003 @api @ui @op:Retention.sendNudges @negative
        // Given a coordinator has the Console open on Retention
        // And 201 at-risk volunteers
        // When the coordinator checks all 201 and clicks Send nudge
        // Then the step shows the message for "PW_Error_Too_Many"
        // And no email is queued
    });

    test.fixme('An at-risk list of 200 people stays usable @card:RET-003', { tag: '@ui' }, async () => {
        // Tags: @card:RET-003 @ui @op:Retention.listAtRiskVolunteers @bulk
        // Given a coordinator has the Console open on Retention
        // And 200 volunteers with Lapse Risk "High"
        // When the coordinator opens the At risk list
        // Then the list shows the people a page at a time, highest risk first
        // And the coordinator can reach every page and every row with the keyboard alone
    });

    test.fixme('The Retention screen works with the keyboard alone @card:RET-003', { tag: '@ui' }, async () => {
        // Tags: @card:RET-003 @ui @a11y
        // Given a coordinator has the Console open on Retention
        // When the coordinator checks two people and sends a nudge using only the keyboard
        // Then every control is reachable with Tab and shows a visible focus ring
        // And axe finds no WCAG 2.1 AA violations on the At risk list or the Send nudge box
    });
});
