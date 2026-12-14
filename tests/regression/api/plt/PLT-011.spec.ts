// Regression script for PLT-011 (API, through the Apex REST resources): Read the portal address once a transaction.
// Skeleton written by tools/generators/regression from the @card:PLT-011 scenarios in
// score/acceptance/plt.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PLT-011 Read the portal address once a transaction', () => {
    test.fixme(
        'A transaction that builds 200 portal links reads the portal address once @card:PLT-011',
        { tag: '@api' },
        async () => {
            // Tags: @card:PLT-011 @api @system @bulk
            // Given the Portal Address is "https://volunteer.example.org"
            // When one transaction calls PW_PortalAddress.baseUrl 200 times
            // Then every call answers "https://volunteer.example.org"
            // And the transaction uses at most 2 SOQL queries for it
        }
    );
});
