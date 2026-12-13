// Shared Playwright fixtures for journeys and article screenshots.
//
//   import { test, expect } from '../lib/fixtures';
//   test('my article @article:my-slug', async ({ page, org }) => {
//       await org.open('{{org}}/lightning/n/PW_Console#/home');
//       await captureStep(page, 'my-slug', 1);
//   });
//
// `org` logs the page in only when a test asks for it, so terminal-only
// articles run without an org.

import { test as base, expect } from '@playwright/test';
import { loginToOrg, type OrgSession } from './org-auth.ts';

export const test = base.extend<{ org: OrgSession }>({
    org: async ({ page }, provide) => {
        const session = await loginToOrg(page);
        await provide(session);
    }
});

export { expect };
