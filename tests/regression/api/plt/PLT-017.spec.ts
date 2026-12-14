// Regression script for PLT-017 (API, through the Apex REST resources): Stand in for contract operations not built yet, so a fresh build compiles.
// Skeleton written by tools/generators/regression from the @card:PLT-017 scenarios in
// score/acceptance/plt.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PLT-017 Stand in for contract operations not built yet, so a fresh build compiles', () => {
    test.fixme(
        'A fresh build compiles while some operations are not built yet @card:PLT-017',
        { tag: '@api' },
        async () => {
            // Tags: @card:PLT-017 @api
            // Given m1/integration with SET-011, SET-012, TRN-007, and ASG-014 merged
            // When the maintainer runs npm run contracts:gaps and deploys force-app/core to a fresh scratch org
            // Then no live service lacks an operation its contract declares, and the deploy compiles
            // And Hours.sumHours answers "PW_Error_Not_Implemented" until HRS-014 builds it
        }
    );
});
