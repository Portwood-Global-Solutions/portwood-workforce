// Regression script for PRV-012 (API, through the Apex REST resources): Provider slots service: hourly and per-shift stipends.
// Skeleton written by tools/generators/regression from the @card:PRV-012 scenarios in
// score/acceptance/prv.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

// Reviewed by PRV-010. Every scenario here waits for a helper the regression harness does not have
// yet; each test.fixme names it. They stay fixme, so this card stays open until those helpers land.

test.describe('PRV-012 Provider slots service: hourly and per-shift stipends', () => {
    test.fixme('Hourly and per-shift stipends join the payout batch @card:PRV-012', { tag: '@api' }, async () => {
        // Not built yet: needs a setup helper for Stipend Rules and a volunteer's approved hours and attended
        // shifts in one period. The regression sample data's hours and rules are random, and the card operations
        // that make them (Hours, Assignments) need their own setup first.
        // Tags: @card:PRV-012 @api @op:ProviderSlots.buildPayoutBatch
        // Given Portwood Settings Stipends On is checked
        // And Stipend Rules "Tutor hourly" Per Hour 15 for Role "Tutor" and "Event day flat" Per Shift 50 for Program "Events"
        // And "Ava Reed" has 3 approved hours as a "Tutor" and one attended "Events" shift in the period, and one no-show
        // When a coordinator builds the payout batch for the period
        // Then Ava's Payout is 95.00 (3 hours at 15 and one shift at 50), and the no-show pays nothing
        // And the call stays within 5 SOQL queries and 4 DML statements
    });
});
