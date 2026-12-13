// Regression script for MSG-010 (API, through the Apex REST resources): Messaging service: tags for message audiences.
// Skeleton written by tools/generators/regression from the @card:MSG-010 scenarios in
// score/acceptance/msg.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('MSG-010 Messaging service: tags for message audiences', () => {
    test.fixme('Send news to everyone with a tag @card:MSG-010', { tag: '@api' }, async () => {
        // Tags: @card:MSG-010 @api @op:Messaging.sendMessage
        // Given the tag model from the score's tag amendment
        // And volunteers "Ava Reed" and "Ben Ortiz" tagged "Spanish speakers", both with News Email Opt-In checked, and "Cy Lane" not tagged
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // When "Casey Coordinator" calls Messaging.sendMessage to the Tag audience "Spanish speakers" with a subject, a body, and no kind
        // Then the call succeeds and returns a SendResult with queued 2
        // And the Bulk Send has Kind "News"
    });
});
