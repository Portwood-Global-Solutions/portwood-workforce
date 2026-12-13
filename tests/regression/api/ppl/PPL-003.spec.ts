// Regression script for PPL-003 (API, through the Apex REST resources): People service: a household Account for every volunteer.
// Skeleton written by tools/generators/regression from the @card:PPL-003 scenarios in
// score/acceptance/ppl.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PPL-003 People service: a household Account for every volunteer', () => {
    test.fixme('A new volunteer gets a household Account of their own @card:PPL-003', { tag: '@api' }, async () => {
        // Tags: @card:PPL-003 @api @op:People.assignHouseholds @system
        // Given an org with no Person Accounts and no NPSP
        // And Portwood Settings has Make Households checked and Household Owner "Hana Owner", an active user with a role
        // And no session
        // When anyone signs up as "Noa Park" with email "noa.park@example.org", and staff add a volunteer "Ava Reed"
        //   """
        //   Contact (FirstName, LastName, Email, PW_Volunteer_Status__c, AccountId, PW_Manages_Household__c)
        //   Account (Name, OwnerId, PW_Is_Household__c)
        //   """
        // Then Noa's Contact has Account "Park Household" with Household checked, owned by "Hana Owner", and Manages Household checked
        // And Ava's Contact has its own Account "Reed Household"
    });

    test.fixme(
        'People who are not volunteers, or already have an Account, are left alone @card:PPL-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:PPL-003 @api @op:People.assignHouseholds @system @negative
            // Given Portwood Settings has Make Households checked and a Household Owner
            // And a Contact "Dana Lee" with no Volunteer Status and no Account, and a volunteer "Cy Lane" in Account "Acme Logistics"
            // When the system runs assignHouseholds for Dana and Cy
            // Then the answer is 0, Dana still has no Account, and Cy is still in "Acme Logistics"
            // And no Account is created
        }
    );

    test.fixme(
        'The nightly job gives 200 volunteers without an Account a household @card:PPL-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:PPL-003 @api @op:People.assignHouseholds @system @bulk
            // Given Portwood Settings has Make Households checked and a Household Owner
            // And 200 volunteers made by the factory with no Account, as if loaded with triggers off
            // When PW_HouseholdJob runs
            // Then each of the 200 has a household Account of their own, and no two share one
            // And each batch stays within 3 SOQL queries, 2 DML statements, and 2000 ms of CPU
        }
    );

    test.fixme(
        'Orgs with Person Accounts or NPSP households keep their own model @card:PPL-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:PPL-003 @api @op:People.assignHouseholds @system @negative
            // Given an org with Person Accounts
            // And a volunteer Contact with no Account
            // When the system runs assignHouseholds for that Contact
            // Then the answer is 0 and no Account is created
            // And with Make Households unchecked, an org with neither also answers 0
        }
    );
});
