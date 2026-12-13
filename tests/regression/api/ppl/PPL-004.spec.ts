// Regression script for PPL-004 (API, through the Apex REST resources): People service: remove household Accounts left empty.
// Skeleton written by tools/generators/regression from the @card:PPL-004 scenarios in
// score/acceptance/ppl.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PPL-004 People service: remove household Accounts left empty', () => {
    test.fixme(
        'A household Account left empty by a merge is removed at night @card:PPL-004',
        { tag: '@api' },
        async () => {
            // Tags: @card:PPL-004 @api @op:People.removeEmptyHouseholds @system
            // Given an org without the NPSP household model
            // And volunteers "Noa Park" in "Park Household" and "Noa Park" (a duplicate) in "Park Household 2", both with Household checked
            // And staff merge the duplicate into the first "Noa Park"
            //   """
            //   Account (Name, PW_Is_Household__c)
            //   """
            // When PW_HouseholdCleanupJob runs
            // Then "Park Household 2" is in the Recycle Bin and "Park Household" is unchanged
            // And the answer is 1
        }
    );

    test.fixme(
        'A household Account that still has a Contact, an Opportunity, or a Case is kept @card:PPL-004',
        { tag: '@api' },
        async () => {
            // Tags: @card:PPL-004 @api @op:People.removeEmptyHouseholds @system @negative
            // Given household Accounts "Lee Household" with a Contact, "Gray Household" with no Contact and an Opportunity, and "Cole Household" with no Contact and a Case
            // And an Account "Acme Logistics" with no Contact and Household unchecked
            // When the system runs removeEmptyHouseholds for all 4
            // Then the answer is 0 and all 4 Accounts are unchanged
        }
    );

    test.fixme('The nightly job removes 200 empty household Accounts @card:PPL-004', { tag: '@api' }, async () => {
        // Tags: @card:PPL-004 @api @op:People.removeEmptyHouseholds @system @bulk
        // Given 200 household Accounts with Household checked and no Contact, Opportunity, Case, or Volunteer Group
        // When PW_HouseholdCleanupJob runs
        // Then all 200 are in the Recycle Bin
        // And each batch stays within 3 SOQL queries, 1 DML statement, and 2000 ms of CPU
    });
});
