// Logs a Playwright page into a scratch org with the Salesforce CLI.
//
// It asks `sf org open --url-only --json` for a one-time login URL at run time,
// opens it, and forgets it. The URL is never written to disk, never logged, and
// never put in an error message, because it carries a live session.

import { execFile } from 'node:child_process';
import { promisify } from 'node:util';
import type { Page } from '@playwright/test';
import { waitForLightning } from './capture.ts';

const run = promisify(execFile);
const ALIAS = /^[A-Za-z0-9._@-]+$/;

export interface OrgSession {
    /** The org's Lightning origin, such as https://example.lightning.force.com. Not secret. */
    origin: string;
    /** Turns "{{org}}/lightning/setup/DeployStatus/home" or "/lightning/..." into a full URL. */
    resolve(link: string): string;
    /** Opens a deep link and waits for Lightning to settle. */
    open(link: string): Promise<void>;
}

/** The org alias for this run, from the runner (--org) or the PW_ORG_ALIAS variable. */
export function orgAlias(): string {
    const alias = process.env.PW_ORG_ALIAS ?? '';
    if (!ALIAS.test(alias)) {
        throw new Error('Set the org alias: npm run docs:screenshots -- --org <alias>');
    }
    return alias;
}

async function loginUrl(alias: string): Promise<string> {
    let stdout: string;
    try {
        ({ stdout } = await run('sf', ['org', 'open', '--url-only', '--json', '--target-org', alias], {
            maxBuffer: 1024 * 1024,
            // Playwright sets FORCE_COLOR for its workers; color codes would break the JSON.
            env: {
                ...process.env,
                FORCE_COLOR: '0',
                NO_COLOR: '1',
                SF_JSON_TO_STDOUT: 'true',
                SF_DISABLE_TELEMETRY: 'true'
            }
        }));
    } catch {
        throw new Error(
            `The Salesforce CLI could not open org "${alias}". Check it with: sf org display --target-org ${alias}`
        );
    }
    // The CLI can print notices before the JSON, so start at the line that opens it.
    // Remove any color codes (ESC [ ... letter) that slip through.
    const clean = stdout.replace(new RegExp(`${String.fromCharCode(27)}\\[[0-9;]*[A-Za-z]`, 'g'), '');
    const start = clean.search(/^\{\s*$/m);
    let parsed: { status?: number; result?: { url?: string } };
    try {
        parsed = JSON.parse(clean.slice(Math.max(start, 0)));
    } catch {
        throw new Error(`The Salesforce CLI answer for org "${alias}" was not JSON.`);
    }
    const url = parsed.result?.url;
    if (parsed.status !== 0 || !url || !url.startsWith('https://')) {
        throw new Error(`The Salesforce CLI gave no login URL for org "${alias}".`);
    }
    return url;
}

/** Logs the page into the org and returns helpers for deep links. */
export async function loginToOrg(page: Page, alias: string = orgAlias()): Promise<OrgSession> {
    const url = await loginUrl(alias);
    await page.goto(url, { waitUntil: 'domcontentloaded' });
    await page.waitForURL(/\/lightning\//, { timeout: 90_000 });
    await waitForLightning(page);
    const origin = new URL(page.url()).origin;

    const resolve = (link: string): string => {
        const path = link.startsWith('{{org}}') ? link.slice('{{org}}'.length) : link;
        if (!path.startsWith('/')) {
            throw new Error(`Deep link "${link}" must start with {{org}}/ or /.`);
        }
        return origin + path;
    };
    return {
        origin,
        resolve,
        async open(link: string) {
            await page.goto(resolve(link), { waitUntil: 'domcontentloaded' });
            await waitForLightning(page);
        }
    };
}
