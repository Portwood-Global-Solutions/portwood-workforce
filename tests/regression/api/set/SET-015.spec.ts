// Regression script for SET-015 (API, through the Apex REST resources): Seed: leaders in their groups, partner employees, and hours added up.
// Skeleton written by tools/generators/regression from the @card:SET-015 scenarios in
// score/acceptance/set.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('SET-015 Seed: leaders in their groups, partner employees, and hours added up', () => {
    test.fixme("The seed puts every group's leader in the group @card:SET-015", { tag: '@api' }, async () => {
        // Tags: @card:SET-015 @api
        // Given a scratch org loaded with npm run seed
        // Then every Volunteer Group with a Leader has a Group Member record for that Leader with Member Type "Leader"
        // And no group has a second Leader member
    });

    test.fixme('The seed gives each corporate partner a few employees @card:SET-015', { tag: '@api' }, async () => {
        // Tags: @card:SET-015 @api
        // Given a scratch org loaded with npm run seed
        // Then every Account with Corporate Partner checked has 3 to 5 adult Contacts whose Account it is
        // And its Partner Contact is one of them
        // And every Company Team group with that Account is led by, and made of, those employees
    });

    test.fixme('The seed adds up hours after it loads @card:SET-015', { tag: '@api' }, async () => {
        // Tags: @card:SET-015 @api
        // Given a scratch org loaded with npm run seed
        // Then Contacts with approved hours this year have Hours This Year above 0
        // And each Volunteer Group's Hours This Year is the sum of its members' Hours This Year
    });
});
