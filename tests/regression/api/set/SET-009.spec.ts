// Regression script for SET-009 (API, through the Apex REST resources): Sample data loader: people, places, and words.
// Skeleton written by tools/generators/regression from the @card:SET-009 scenarios in
// score/acceptance/set.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('SET-009 Sample data loader: people, places, and words', () => {
    test.fixme('Sample people look real and are safe to email @card:SET-009', { tag: '@api' }, async () => {
        // Tags: @card:SET-009 @api
        // Given an admin
        // When the sample data job makes 200 Contacts
        // Then every Contact has a first name, a last name, and an email ending in "@example.org"
        // And every phone number is in the 555-01xx range
        // And every address has a street, a city, a state, and a postal code
    });

    test.fixme('Sample households and guardians hang together @card:SET-009', { tag: '@api' }, async () => {
        // Tags: @card:SET-009 @api
        // Given an admin
        // When the sample data job makes the plan's households
        // Then the people of a household share one last name and one street
        // And every sample person under 18 has a guardian who is an adult in the same household
    });
});
