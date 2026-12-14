// Regression script for SET-016 (API, through the Apex REST resources): Sample data loader: leaders in their groups, partner employees, and hours added up.
// Skeleton written by tools/generators/regression from the @card:SET-016 scenarios in
// score/acceptance/set.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('SET-016 Sample data loader: leaders in their groups, partner employees, and hours added up', () => {
    test.fixme(
        'Sample data loaded in Set up Portwood has leaders in their groups, partner employees, and hours added up @card:SET-016',
        { tag: '@api' },
        async () => {
            // Tags: @card:SET-016 @api
            // Given an admin
            // When the admin loads Small sample data and the job finishes
            // Then every group's Leader is a Leader member of it
            // And every Corporate Partner account has 3 to 5 adult employees, including its Partner Contact
            // And Contacts and groups show Hours This Year without waiting for the night
        }
    );
});
