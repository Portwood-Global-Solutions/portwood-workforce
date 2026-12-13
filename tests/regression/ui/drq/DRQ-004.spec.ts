// Regression script for DRQ-004 (UI, through the screens): Get or delete your data.
// Skeleton written by tools/generators/regression from the @card:DRQ-004 scenarios in
// score/acceptance/drq.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('DRQ-004 Get or delete your data', () => {
    test.fixme('A volunteer asks for a copy and downloads it @card:DRQ-004', { tag: '@ui' }, async () => {
        // Tags: @card:DRQ-004 @api @ui @op:DataRequests.requestMyDataAction @op:DataRequests.downloadMyData @guest
        // Given a volunteer "Ana Ruiz" with 2 Assignments and 1 Time Entry
        // And Ana is signed in to the portal
        // When Ana clicks her name, then My data, then Get a copy, and downloads the copy
        // Then a Data Request of Type "Copy of My Data" exists for Ana
        // And the page says her request was received
        // And the downloaded JSON file holds her 2 Assignments and 1 Time Entry
    });

    test.fixme('A deletion request goes to the admin @card:DRQ-004', { tag: '@ui' }, async () => {
        // Tags: @card:DRQ-004 @api @ui @op:DataRequests.requestMyDataAction @guest
        // Given a volunteer "Ana Ruiz" is signed in to the portal
        // And an admin with the Admin permission set group
        // When Ana clicks Delete my data on the My data page and confirms
        // Then a Data Request of Type "Delete My Data" and Status "Received" exists for Ana
        // And the page says an admin will look at it and she will get an email
        // And the admin sees Ana's request in listDataRequests with status "Received"
        // And Ana's Contact is not changed yet
    });

    test.fixme(
        'A copy is built only for the signed-in person and never stored @card:DRQ-004',
        { tag: '@ui' },
        async () => {
            // Tags: @card:DRQ-004 @api @ui @op:DataRequests.downloadMyData @guest @security
            // Given volunteers "Ana Ruiz" and "Ben Cole"
            // And Ana downloaded her data
            // And Ben is signed in to the portal
            // When Ben downloads his data, with a request body that also names Ana's Contact Id
            // Then the call is refused with "PW_Error_Validation" for the unknown field
            // And when Ben downloads with an empty body, the content holds only Ben's records
            // And no ContentVersion, URL, or link to either copy exists to share
        }
    );

    test.fixme('The My data page explains a request that is already open @card:DRQ-004', { tag: '@ui' }, async () => {
        // Tags: @card:DRQ-004 @ui @op:DataRequests.requestMyDataAction @guest @negative
        // Given a volunteer "Ana Ruiz" with an open Data Request of Type "Copy of My Data"
        // And Ana is signed in to the portal
        // When Ana clicks Get a copy and the answer is "PW_Error_Drq_Already_Requested"
        // Then the page shows that message in plain words
    });

    test.fixme('The My data page explains too many download tries @card:DRQ-004', { tag: '@ui' }, async () => {
        // Tags: @card:DRQ-004 @ui @op:DataRequests.downloadMyData @guest @negative
        // Given a volunteer "Ana Ruiz" is signed in to the portal
        // When Ana downloads her copy and the answer is "PW_Error_Rate_Limited"
        // Then the page shows that message in plain words
    });

    test.fixme(
        'The My data page sends a person without a live session to Sign in @card:DRQ-004',
        { tag: '@ui' },
        async () => {
            // Tags: @card:DRQ-004 @ui @op:DataRequests.requestMyDataAction @guest @security
            // Given the browser holds no session
            // When a person opens the My data page
            // Then the page shows Sign in and calls no signed-in operation
            // And when a stored session answers 401 on Get a copy, the stored session is cleared and Sign in is shown
            // And the session goes only in the POST body, never in a URL or a log line
        }
    );

    test.fixme(
        'The My data page works by keyboard, on a small screen, and zoomed in @card:DRQ-004',
        { tag: '@ui' },
        async () => {
            // Tags: @card:DRQ-004 @ui @op:DataRequests.requestMyDataAction @guest @a11y
            // Given a volunteer "Ana Ruiz" is signed in to the portal
            // When Ana uses the My data page with only the keyboard at 320 px wide and at 200% zoom
            // Then every control is reachable with visible focus and nothing is cut off
            // And axe finds no WCAG 2.1 AA violations
        }
    );
});
