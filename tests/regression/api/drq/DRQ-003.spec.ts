// Regression script for DRQ-003 (API, through the Apex REST resources): Handle a data request.
// Skeleton written by tools/generators/regression from the @card:DRQ-003 scenarios in
// score/acceptance/drq.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('DRQ-003 Handle a data request', () => {
    test.fixme('An admin approves a deletion and the person is anonymized @card:DRQ-003', { tag: '@api' }, async () => {
        // Tags: @card:DRQ-003 @api @ui @op:DataRequests.listDataRequests @op:DataRequests.decideDataRequests
        // Given a volunteer "Ana Ruiz" with a Data Request of Type "Delete My Data" and Status "Received" and no Waiver Signature
        // And an admin on the Privacy screen
        // When the admin opens Ana's request and clicks Approve
        // Then the queue shows the request as Completed
        // And Ana's name on her Contact is a placeholder and Anonymized On is today
        // And Ana's portal sessions are revoked
    });

    test.fixme('Hours totals stay after anonymizing @card:DRQ-003', { tag: '@api' }, async () => {
        // Tags: @card:DRQ-003 @api @ui @op:DataRequests.anonymizeContacts
        // Given a volunteer "Ana Ruiz" with 40 approved hours in Program "Community Meals"
        // And the Program's approved-hours total is 300
        // And an admin on the Privacy screen
        // When the admin anonymizes Ana
        // Then the screen shows 40 hours kept
        // And the Program's approved-hours total is still 300
        // And Ana's Lifetime Hours are still 40
    });

    test.fixme('A copy request makes a file the person can download @card:DRQ-003', { tag: '@api' }, async () => {
        // Tags: @card:DRQ-003 @api @ui @op:DataRequests.decideDataRequests
        // Given a volunteer "Ana Ruiz" with a Data Request of Type "Copy of My Data" and Status "Received"
        // And an admin on the Privacy screen
        // When the admin opens Ana's request and clicks Approve
        // Then the queue shows the request as Completed
        // And a "Your data is ready" email is queued for Ana with a link to My data in the portal
        // And when Ana signs in and downloads her data she gets a JSON file of her records
    });
});
