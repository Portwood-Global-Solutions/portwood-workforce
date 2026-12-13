// Regression script for PRV-012 (API, through the Apex REST resources): Provider slots service: hourly and per-shift stipends.
// Skeleton written by tools/generators/regression from the @card:PRV-012 scenarios in
// score/acceptance/prv.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PRV-012 Provider slots service: hourly and per-shift stipends', () => {
    test.fixme('Hourly and per-shift stipends join the payout batch @card:PRV-012', { tag: '@api' }, async () => {
        // Tags: @card:PRV-012 @api @op:ProviderSlots.buildPayoutBatch
        // Given Portwood Settings Stipends On is checked
        // And Stipend Rules "Tutor hourly" Per Hour 15 for Role "Tutor" and "Event day flat" Per Shift 50 for Program "Events"
        // And "Ava Reed" has 3 approved hours as a "Tutor" and one attended "Events" shift in the period, and one no-show
        // When a coordinator builds the payout batch for the period
        // Then Ava's Payout is 95.00 (3 hours at 15 and one shift at 50), and the no-show pays nothing
        // And the call stays within 5 SOQL queries and 4 DML statements
    });
});
