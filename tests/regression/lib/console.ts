// Opens a Portwood Console route in a logged-in page.
//
// The Console is a UI bundle with a CustomApplication target. A deep link on the org's Lightning host,
// {{org}}/app/c__PW_Console#/<route>, redirects to the bundle's own host and keeps the hash route
// (force-app/core/main/default/uiBundles/PW_Console/README.md, "Opening the Console").

import type { Page } from '@playwright/test';
import type { OrgSession } from '../../journeys/lib/org-auth.ts';
import { expect } from './fixtures.ts';

export const CONSOLE_PATH = '/app/c__PW_Console';

/** The deep link for a Console route, as task cards and articles write it. */
export function consoleLink(route: string): string {
    return `{{org}}${CONSOLE_PATH}#/${route.replace(/^[#/]+/, '')}`;
}

/** Opens a Console route and waits until the Console has drawn its main area. */
export async function openConsole(page: Page, org: OrgSession, route: string): Promise<void> {
    await org.open(consoleLink(route));
    await expect(page).toHaveURL((url) => url.pathname === CONSOLE_PATH, { timeout: 60_000 });
    await expect(page.getByRole('main')).toBeVisible({ timeout: 60_000 });
}
