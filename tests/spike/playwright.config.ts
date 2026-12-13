/**
 * Movement 0 React guest spike. Runs against a deployed site; nothing here is mocked.
 *
 * Required environment:
 *   PW_SPIKE_SITE_URL         the site home, for example https://<my-domain>.my.site.com/volunteer
 *   PW_SPIKE_TOKEN            a small org mode session key whose digest is in PW_Spike_Session__c
 *   PW_SPIKE_RECORD_ID        the Id of one PW_Spike_Opportunity__c, used to try direct reads
 * Optional (large org mode):
 *   PW_SPIKE_PORTAL_USERNAME  a portal user who is a member of the site
 *   PW_SPIKE_PORTAL_PASSWORD  that user's test password (scratch org only)
 *
 * Screenshots go to docs/decisions/0001/.
 */
import { defineConfig, devices } from '@playwright/test';

export default defineConfig({
  testDir: '.',
  testMatch: '*.spec.ts',
  timeout: 90_000,
  fullyParallel: false,
  workers: 1,
  reporter: [['list']],
  use: {
    ...devices['Desktop Chrome'],
    trace: 'off',
  },
});
