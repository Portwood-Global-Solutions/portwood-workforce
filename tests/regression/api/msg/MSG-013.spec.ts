// Regression script for MSG-013 (API, through the Apex REST resources): Messaging service: urgent mail only through sendUrgent.
// Skeleton written by tools/generators/regression from the @card:MSG-013 scenarios in
// score/acceptance/msg.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('MSG-013 Messaging service: urgent mail only through sendUrgent', () => {
    test.fixme('Urgent mail goes only through sendUrgent @card:MSG-013', { tag: '@api' }, async () => {
        // Tags: @card:MSG-013 @api @op:Messaging.sendTemplated @system @security
        // Given a volunteer "Ava Reed" with Email "ava@example.org" and Email Opt Out checked
        // When the system calls Messaging.sendTemplated with a PW_Address_Changed send to Ava
        // Then that row fails with "PW_Error_Validation" and no Message is logged for it
        // And PW_MessagingSendsService.sendUrgent with the same send succeeds, and the email is handed to Salesforce now
        // And sendUrgent with a PW_Thank_You send fails that row with "PW_Error_Validation"
        // And npm run scan fails with PW_UrgentMailOnlyFromIdentity for a call to sendUrgent outside force-app/core/identity
    });
});
