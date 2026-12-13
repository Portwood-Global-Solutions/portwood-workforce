// Playwright settings for the regression scripts (CLAUDE.md standing rule 13).
// Run them with: npm run regression [-- --card <ID>] [-- --org <alias> | --fresh]
//
// Two projects over tests/regression/**:
//   regression-api  tests/regression/api/<module>/<CARD-ID>.spec.ts, through Apex REST
//   regression-ui   tests/regression/ui/<module>/<CARD-ID>.spec.ts, through the Console or portal
// The HTML report goes to reports/regression/html (git ignores reports/). Traces, videos, and failure
// pictures are off: they could hold a session, a username, or an org Id.

import { defineConfig } from '@playwright/test';

export default defineConfig({
    testDir: '.',
    outputDir: '../../test-results/regression',
    timeout: 180_000,
    expect: { timeout: 20_000 },
    fullyParallel: false,
    forbidOnly: !!process.env.CI,
    retries: 0,
    workers: Number(process.env.PW_REGRESSION_WORKERS ?? 2),
    reporter: [
        // The whole suite lists 1,900+ fixme skeletons, so it prints one line at a time instead.
        [process.env.PW_REGRESSION_FULL ? 'line' : 'list'],
        ['html', { outputFolder: '../../reports/regression/html', open: 'never' }],
        ['json', { outputFile: '../../reports/regression/results.json' }]
    ],
    use: {
        browserName: 'chromium',
        headless: true,
        viewport: { width: 1280, height: 800 },
        locale: 'en-US',
        timezoneId: 'America/Chicago',
        colorScheme: 'light',
        trace: 'off',
        video: 'off',
        screenshot: 'off'
    },
    projects: [
        {
            name: 'regression-api',
            testMatch: /api\/[^/]+\/[A-Z][A-Z0-9]*-\d{3}\.spec\.ts$/
        },
        {
            name: 'regression-ui',
            testMatch: /ui\/[^/]+\/[A-Z][A-Z0-9]*-\d{3}\.spec\.ts$/
        }
    ]
});
