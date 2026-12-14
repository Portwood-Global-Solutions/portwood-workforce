// Regression script for IDN-013 (API, through the Apex REST resources): Probe the network address portal calls see behind the Experience site.
// Skeleton written by tools/generators/regression from the @card:IDN-013 scenarios in
// score/acceptance/idn.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('IDN-013 Probe the network address portal calls see behind the Experience site', () => {
    test.fixme(
        'Two visitors on different networks get different network keys @card:IDN-013',
        { tag: '@api' },
        async () => {
            // Tags: @card:IDN-013 @api @guest @security
            // Given the portal site in a scratch org with the scratch-only network probe
            // When two visitors on different networks call the probe through the site
            // Then PW_SourceNetwork gives them different keys, each from their own address
            // And a visitor who adds an X-Forwarded-For header of their own keeps their own key
        }
    );
});
