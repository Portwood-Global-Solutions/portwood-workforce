// Regression script for INT-012 (API, through the Apex REST resources): Intake: public applications get past the org's duplicate rules, and the email match comes first.
// Skeleton written by tools/generators/regression from the @card:INT-012 scenarios in
// score/acceptance/int.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe("INT-012 Intake: public applications get past the org's duplicate rules, and the email match comes first", () => {
    test.fixme(
        "A near match under the org's duplicate rules still saves the application @card:INT-012",
        { tag: '@api' },
        async () => {
            // Tags: @card:INT-012 @api @guest @security
            // Given the org has an active Alert duplicate rule on Contact matching name and phone
            // And a Contact "Ava Reed" with phone "555-0100" and email "ava.reed@example.org"
            // When the site guest applies on the Apply page as "Ava Reed", email "ava.r@example.org", phone "555-0100"
            // Then the usual thank-you comes back
            // And a new Contact is saved, and the application has Possible Duplicate checked and Matched an Existing Person unchecked
        }
    );

    test.fixme(
        'A Block duplicate rule links the application to the matched person and leaves it for a coordinator @card:INT-012',
        { tag: '@api' },
        async () => {
            // Tags: @card:INT-012 @api @guest @security
            // Given the org's duplicate rule on Contact blocks a name and phone match
            // And a Contact "Ava Reed" with phone "555-0100" and email "ava.reed@example.org"
            // And the form "Volunteer With Us" has Auto-Approve checked
            // When the site guest applies as "Ava Reed", email "ava.r@example.org", phone "555-0100"
            // Then the usual thank-you comes back, with no error and no 500
            // And the application is linked to the existing "Ava Reed" with Possible Duplicate checked, and her Contact is unchanged
            // And the application stays Submitted, and no welcome email is sent
        }
    );

    test.fixme('The email match is found whatever the namesakes @card:INT-012', { tag: '@api' }, async () => {
        // Tags: @card:INT-012 @api @guest
        // Given 1,000 Contacts named Reed and an older Contact "Ava Reed" with email "ava.reed@example.org"
        // When the site guest applies as "Ava Reed" with email "ava.reed@example.org"
        // Then the application is linked to that Contact, no second Contact is made, and Matched an Existing Person is checked
    });
});
