// Playwright fixtures for the regression scripts (CLAUDE.md standing rule 13).
//
//   import { test, expect } from '../../lib/fixtures.ts';
//   test('A coordinator approves ten entries at once @card:HRS-005', async ({ orgApi }) => { ... });
//
// - `org` logs the page into the org through frontdoor (tests/journeys/lib/org-auth.ts), for UI flows.
// - `orgApi` is an authenticated request context for the org's REST APIs, shared by a worker's tests,
//   plus an anonymous one for checks that a call without a session is refused.
// - `apexRest(path)` turns "chapters/listPublicChapters" into the Portwood Apex REST path.
// The runner (npm run regression) names the org in PW_ORG_ALIAS. No fixture prints or stores a session.

import { test as base, expect } from '@playwright/test';
import { loginToOrg, orgRequestContext, type OrgApi, type OrgSession } from '../../journeys/lib/org-auth.ts';

export const test = base.extend<{ org: OrgSession }, { orgApi: OrgApi }>({
    org: async ({ page }, provide) => {
        await provide(await loginToOrg(page));
    },
    orgApi: [
        async ({ playwright }, provide) => {
            const api = await orgRequestContext(playwright.request);
            await provide(api);
            await api.dispose();
        },
        { scope: 'worker' }
    ]
});

/** The path of a Portwood Apex REST operation: /services/apexrest/portwood/v1/<path>. */
export function apexRest(path: string): string {
    return `/services/apexrest/portwood/v1/${path.replace(/^\/+/, '')}`;
}

export { expect };
