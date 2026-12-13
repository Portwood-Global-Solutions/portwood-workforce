// Logs a Playwright page into a scratch org with the Salesforce CLI, and builds
// authenticated API request contexts for the regression scripts.
//
// It asks `sf org open --url-only --json` for a one-time login URL at run time,
// opens it, and forgets it. The URL is never written to disk, never logged, and
// never put in an error message, because it carries a live session. It is opened
// from inside the page rather than with page.goto, so it is not a step title in
// a Playwright report either.
//
// orgRequestContext asks `sf org display --json` for the org's API host (and
// `sf org auth show-access-token --json` for the session, on CLIs that hide it
// in `org display`), and keeps the session only inside the request context it
// returns.

import { execFile } from 'node:child_process';
import { promisify } from 'node:util';
import type { APIRequest, APIRequestContext, Page } from '@playwright/test';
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
        throw new Error(
            'Set the org alias: npm run docs:screenshots -- --org <alias>, or npm run regression -- --org <alias>'
        );
    }
    return alias;
}

/** Runs an sf CLI command with --json and returns its parsed answer. Errors never carry its output. */
async function sfJson<T>(alias: string, args: string[]): Promise<{ status?: number; result?: T }> {
    let stdout: string;
    try {
        ({ stdout } = await run('sf', [...args, '--json', '--target-org', alias], {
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
    try {
        return JSON.parse(clean.slice(Math.max(start, 0))) as { status?: number; result?: T };
    } catch {
        throw new Error(`The Salesforce CLI answer for org "${alias}" was not JSON.`);
    }
}

async function loginUrl(alias: string): Promise<string> {
    // Land on Lightning home: with no path, a new org can open one.app with no navigation items.
    const parsed = await sfJson<{ url?: string }>(alias, [
        'org',
        'open',
        '--url-only',
        '--path',
        '/lightning/page/home'
    ]);
    const url = parsed.result?.url;
    if (parsed.status !== 0 || !url || !url.startsWith('https://')) {
        throw new Error(`The Salesforce CLI gave no login URL for org "${alias}".`);
    }
    return url;
}

/** Logs the page into the org and returns helpers for deep links. */
export async function loginToOrg(page: Page, alias: string = orgAlias()): Promise<OrgSession> {
    const url = await loginUrl(alias);
    await page.goto('about:blank');
    // The page navigates itself, so the one-time URL is never a step title in a report.
    await page
        .evaluate((target) => {
            window.location.assign(target);
        }, url)
        .catch(() => undefined);
    try {
        await page.waitForURL(/\/lightning\//, { timeout: 90_000 });
    } catch {
        // Playwright's own message lists every address the page passed through, and the login
        // redirects carry the session in theirs, so it is replaced with one that names none.
        throw new Error(`Logging in to org "${alias}" did not reach Lightning within 90 seconds.`);
    }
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
            // Redirects between the org's hosts can carry a session in the address, so a failure
            // keeps only Playwright's first line, with every address taken out, and not the error.
            let failure: string | undefined;
            try {
                await page.goto(resolve(link), { waitUntil: 'domcontentloaded' });
            } catch (error) {
                failure = String((error as Error).message ?? error).split('\n')[0] ?? '';
            }
            if (failure !== undefined) {
                throw new Error(`Opening ${link} failed: ${failure.replace(/https?:\/\/\S+/g, '<address>')}`);
            }
            await waitForLightning(page);
        }
    };
}

/** An authenticated API connection to the org. The session stays inside `request`. */
export interface OrgApi {
    /** Sends the org session with every call. Paths resolve against the org's API host. */
    request: APIRequestContext;
    /** Sends no session at all, for checks that an unauthenticated call is refused. */
    anonymous: APIRequestContext;
    /** The org's API host, such as https://example.my.salesforce.com. Not secret. */
    instanceUrl: string;
    /** The org's API version, such as 67.0. */
    apiVersion: string;
    /** Closes both request contexts. */
    dispose(): Promise<void>;
}

/**
 * Builds request contexts for the org's REST APIs from the Salesforce CLI's session. The session is
 * set as a header on the context and is never returned, logged, or written down.
 */
export async function orgRequestContext(request: APIRequest, alias: string = orgAlias()): Promise<OrgApi> {
    const parsed = await sfJson<{ instanceUrl?: string; apiVersion?: string; accessToken?: string }>(alias, [
        'org',
        'display'
    ]);
    const { instanceUrl, apiVersion } = parsed.result ?? {};
    // `org display` refreshes the session; newer CLIs then hide it there and show it only here.
    let accessToken = parsed.result?.accessToken;
    if (!accessToken || /\s|REDACTED/.test(accessToken)) {
        const shown = await sfJson<{ accessToken?: string }>(alias, ['org', 'auth', 'show-access-token']);
        accessToken = shown.status === 0 ? shown.result?.accessToken : undefined;
    }
    if (parsed.status !== 0 || !instanceUrl?.startsWith('https://') || !accessToken || /\s/.test(accessToken)) {
        throw new Error(`The Salesforce CLI gave no API session for org "${alias}".`);
    }
    const headers = { Accept: 'application/json' };
    const signedIn = await request.newContext({
        baseURL: instanceUrl,
        extraHTTPHeaders: { ...headers, Authorization: `Bearer ${accessToken}` }
    });
    const anonymous = await request.newContext({ baseURL: instanceUrl, extraHTTPHeaders: headers });
    return {
        request: signedIn,
        anonymous,
        instanceUrl,
        apiVersion: apiVersion ?? '',
        async dispose() {
            await signedIn.dispose();
            await anonymous.dispose();
        }
    };
}
