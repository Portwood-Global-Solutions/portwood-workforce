// Playwright fixtures for the regression scripts (CLAUDE.md standing rule 13).
//
//   import { test, expect } from '../../lib/fixtures.ts';
//   test('A coordinator approves ten entries at once @card:HRS-005', async ({ orgApi }) => { ... });
//
// - `org` logs the page into the org through frontdoor (tests/journeys/lib/org-auth.ts), for UI flows.
// - `orgApi` is an authenticated request context for the org's REST APIs, shared by a worker's tests,
//   plus an anonymous one for checks that a call without a session is refused.
// - `apexRest(path)` turns "chapters/listPublicChapters" into the Portwood Apex REST path.
// - `asPersona(name)` acts as a named staff persona ("Casey Coordinator"): `.api` is that user's request
//   context and `.page()` a browser page signed in as that user (lib/personas.ts, PLT-012).
// - `guest` posts portal operations to the portal site with no session, as the real site guest user;
//   `portalSession(guest, contactId)` from lib/portalSession.ts signs a volunteer in (PLT-012).
// The runner (npm run regression) names the org in PW_ORG_ALIAS. No fixture prints or stores a session.

import { test as base, expect, type APIRequest, type Page } from '@playwright/test';
import { loginToOrg, orgAlias, orgRequestContext, type OrgApi, type OrgSession } from '../../journeys/lib/org-auth.ts';
import { ensurePersonas, persona, personaAlias, personaKnown } from './personas.ts';
import { guestContext, type Guest } from './portalSession.ts';

/** A staff persona the script acts as. Nothing here holds a username or a password. */
export interface PersonaSession {
    readonly name: string;
    /** Requests as that user, through its own API session. */
    readonly api: OrgApi;
    /** The persona's User Id, read through its own session. */
    userId(): Promise<string>;
    /** A new browser page signed in as that user through frontdoor. */
    page(): Promise<{ page: Page; org: OrgSession }>;
}

/**
 * An API session for a persona. Makes the persona's user when this machine has none yet (the runner
 * makes only DEFAULT_PERSONAS), and turns it back on when it was turned off to free a license.
 */
async function personaApi(request: APIRequest, name: string): Promise<OrgApi> {
    const org = orgAlias();
    const alias = personaAlias(org, name);
    if (!personaKnown(org, name)) {
        ensurePersonas(org, { names: [name] });
    }
    try {
        return await orgRequestContext(request, alias);
    } catch {
        // A turned-off user cannot sign in; turn it on (freeing a license if needed) and try once more.
        ensurePersonas(org, { names: [name] });
        return orgRequestContext(request, alias);
    }
}

export const test = base.extend<
    { org: OrgSession; asPersona: (name: string) => Promise<PersonaSession>; guest: Guest },
    { orgApi: OrgApi }
>({
    org: async ({ page }, provide) => {
        await provide(await loginToOrg(page));
    },
    asPersona: async ({ playwright, browser }, provide) => {
        const opened: Array<() => Promise<void>> = [];
        await provide(async (name: string) => {
            persona(name); // an unknown name fails here, before any request
            const alias = personaAlias(orgAlias(), name);
            const api = await personaApi(playwright.request, name);
            opened.push(() => api.dispose());
            let userId: string | undefined;
            return {
                name,
                api,
                async userId() {
                    if (!userId) {
                        const response = await api.request.get(`/services/data/v${api.apiVersion}/chatter/users/me`);
                        userId = ((await response.json()) as { id: string }).id;
                    }
                    return userId;
                },
                async page() {
                    const context = await browser.newContext();
                    opened.push(() => context.close());
                    const page = await context.newPage();
                    return { page, org: await loginToOrg(page, alias) };
                }
            };
        });
        for (const close of opened.reverse()) {
            await close();
        }
    },
    guest: async ({ playwright, orgApi }, provide) => {
        const guest = await guestContext(playwright.request, orgApi);
        await provide(guest);
        await guest.dispose();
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
