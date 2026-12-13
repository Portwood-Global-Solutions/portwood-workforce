// Playwright settings for golden journeys and how-to article screenshots.
// Run article screenshots with: npm run docs:screenshots -- --org <alias> [--article <slug>]

import { defineConfig } from '@playwright/test';

export default defineConfig({
    testDir: '.',
    outputDir: '../../test-results/journeys',
    timeout: 180_000,
    expect: { timeout: 20_000 },
    fullyParallel: false,
    forbidOnly: !!process.env.CI,
    retries: 0,
    reporter: [['list']],
    use: {
        browserName: 'chromium',
        headless: true,
        viewport: { width: 1280, height: 800 },
        deviceScaleFactor: 2,
        locale: 'en-US',
        timezoneId: 'America/Chicago',
        colorScheme: 'light',
        // Traces, videos, and failure pictures can hold the login URL or a real
        // username, so none are kept.
        trace: 'off',
        video: 'off',
        screenshot: 'off'
    },
    projects: [
        {
            // One file per article: tests/journeys/docs/<slug>.docs.ts, tagged @article:<slug>.
            name: 'docs',
            testMatch: /docs\/.*\.docs\.ts$/,
            workers: 1
        },
        {
            // Golden journeys from later movements: tests/journeys/golden/*.spec.ts.
            name: 'journeys',
            testMatch: /golden\/.*\.spec\.ts$/
        }
    ]
});
