// Regression script for PRV-019 (API, through the Apex REST resources): Outbox: publish Portwood events as the Automated Process user.
// Skeleton written by tools/generators/regression from the @card:PRV-019 scenarios in
// score/acceptance/prv.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PRV-019 Outbox: publish Portwood events as the Automated Process user', () => {
    test.fixme(
        'A Portwood event saved to the outbox is published by the Automated Process user @card:PRV-019',
        { tag: '@api' },
        async () => {
            // Tags: @card:PRV-019 @api @op:ProviderSlots.publishOutboxEvents @system @security
            // Given Change Data Capture is on for Outgoing Provider Request (PW_Provider_Outbox__c)
            // And no Portwood permission set, and not the site guest, has Create on "Application Submitted" (PW_Application_Submitted__e)
            // When PW_OutboxEvents saves an Outgoing Provider Request with Kind "Application Submitted" for Application "APP-1"
            // Then within a minute one "Application Submitted" event for "APP-1" is published, and its CreatedById is the Automated Process user
            // And the row has Sent On set, and no Provider Request event (PW_Provider_Request__e) is published for it
            // When the row changes again
            // Then no second event is published
        }
    );
});
