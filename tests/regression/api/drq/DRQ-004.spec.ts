// Regression script for DRQ-004 (API, through the Apex REST resources): Get or delete your data.
// Skeleton written by tools/generators/regression from the @card:DRQ-004 scenarios in
// score/acceptance/drq.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('DRQ-004 Get or delete your data', () => {
    test.fixme('A volunteer asks for a copy and downloads it @card:DRQ-004', { tag: '@api' }, async () => {
        // Tags: @card:DRQ-004 @api @ui @op:DataRequests.requestMyDataAction @op:DataRequests.downloadMyData @guest
        // Given a volunteer "Ana Ruiz" with 2 Assignments and 1 Time Entry
        // And Ana is signed in to the portal
        // When Ana clicks her name, then My data, then Get a copy, and downloads the copy
        // Then a Data Request of Type "Copy of My Data" exists for Ana
        // And the page says her request was received
        // And the downloaded JSON file holds her 2 Assignments and 1 Time Entry
    });

    test.fixme('A deletion request goes to the admin @card:DRQ-004', { tag: '@api' }, async () => {
        // Tags: @card:DRQ-004 @api @ui @op:DataRequests.requestMyDataAction @guest
        // Given a volunteer "Ana Ruiz" is signed in to the portal
        // And an admin with the Admin permission set
        // When Ana clicks Delete my data on the My data page and confirms
        // Then a Data Request of Type "Delete My Data" and Status "Received" exists for Ana
        // And the page says an admin will look at it and she will get an email
        // And the admin sees Ana's request in listDataRequests with status "Requested"
        // And Ana's Contact is not changed yet
    });

    test.fixme('A copy link works only for that person @card:DRQ-004', { tag: '@api' }, async () => {
        // Tags: @card:DRQ-004 @api @ui @op:DataRequests.downloadMyData @guest @security
        // Given volunteers "Ana Ruiz" and "Ben Cole"
        // And Ana downloaded her data and got a downloadUrl
        // And Ben is signed in to the portal
        // When Ben opens Ana's downloadUrl
        // Then Ben does not get Ana's file
        // And opening the same downloadUrl with no session does not return the file either
        // And Ben's own download holds only Ben's records
    });
});
