// Regression script for PLT-013 (API, through the Apex REST resources): Code Analyzer: catch a local named like a class constant.
// Skeleton written by tools/generators/regression from the @card:PLT-013 scenarios in
// score/acceptance/plt.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PLT-013 Code Analyzer: catch a local named like a class constant', () => {
    test.fixme('A local named like a class constant fails the scan @card:PLT-013', { tag: '@api' }, async () => {
        // Tags: @card:PLT-013 @api @negative
        // Given a class with the constant MAX_ROWS and a method with a local named max_rows
        // When the Code Analyzer scan runs with Portwood's custom rules
        // Then the scan fails, naming the class, the line, and the rule
        // And the same local in a class without that constant passes
    });
});
