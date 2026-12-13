// Regression script for PLT-004 (API, through the Apex REST resources): LWC test harness.
// Skeleton written by tools/generators/regression from the @card:PLT-004 scenarios in
// score/acceptance/plt.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PLT-004 LWC test harness', () => {
    test.fixme('The LWC tests run with axe checks in one command @card:PLT-004', { tag: '@api' }, async () => {
        // Tags: @card:PLT-004 @api
        // Given the sample component under tools/lwc-harness with a labelled input
        // When npm run test:lwc runs
        // Then its Jest test passes under sfdx-lwc-jest with the sa11y WCAG 2.1 AA rules
        // And when the label is removed the same run fails and names the axe rule and the element
    });

    test.fixme(
        'The local gate and the GitHub static checks run the LWC tests @card:PLT-004',
        { tag: '@api' },
        async () => {
            // Tags: @card:PLT-004 @api
            // When npm run ci:local runs with --fast and with --full, and the GitHub static checks run
            // Then each runs npm run test:lwc and fails when it fails
            // And with no LWC under force-app yet, each passes and says no LWC tests were found
        }
    );
});
