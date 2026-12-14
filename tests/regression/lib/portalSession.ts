// Portal (guest) calls and portal sessions for the regression scripts (PLT-012).
//
// - siteBase(api) finds the portal's API root in the org (the Experience site's /sf/api proxy).
// - guestContext(request, api) is a request context on that address with no session at all, so a
//   call reaches a PW_Guest*Resource as the real site guest user, the way an outsider's would.
// - portalSession(guest, contactId) signs a volunteer in, small org mode. The magic-link email is
//   replaced by a test double: the admin issues the sign-in challenge through the same core code that
//   requestSignIn uses (PW_LoginChallengeDomain.issue, saved through PW_IdentitySystem), and the
//   double hands the one-time link value back to the script instead of emailing it. The script then
//   trades it through the real public exchangeLink as the site guest. No email is sent, so a script
//   never uses the scratch org's 15 emails a day, and never reads a real mailbox.
//
// The session key stays inside the returned PortalSession: it is added to each call's body and never
// returned, printed, or written down. The one-time link value lives only in memory until it is traded.

import { execFile } from 'node:child_process';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { promisify } from 'node:util';
import type { APIRequest, APIRequestContext, APIResponse } from '@playwright/test';
import { orgAlias, type OrgApi } from '../../journeys/lib/org-auth.ts';

const run = promisify(execFile);
/** The portal site the scripts sign in to. */
export const PORTAL_SITE = 'PW_Volunteer_Portal';
const ID = /^[a-zA-Z0-9]{15}(?:[a-zA-Z0-9]{3})?$/;

/** The Apex REST path of a Portwood portal operation, relative to the site's API root. */
export function guestRest(path: string): string {
    return `services/apexrest/portwood/v1/${path.replace(/^\/+/, '')}`;
}

interface DomainSiteRow {
    PathPrefix: string | null;
    Domain: { Domain: string } | null;
    Site: { Name: string } | null;
}

const bases = new Map<string, string>();

/**
 * The portal's API root with a trailing slash, such as https://example.my.site.com/volunteer/sf/api/:
 * the Experience site's own proxy, the path the React portal calls. Not secret. Read once per org from
 * the DomainSite table as the admin. Without the Experience site, the site's Salesforce Sites address.
 */
export async function siteBase(api: OrgApi): Promise<string> {
    const cached = bases.get(api.instanceUrl);
    if (cached) {
        return cached;
    }
    const soql = `SELECT PathPrefix, Domain.Domain, Site.Name FROM DomainSite WHERE Site.Name LIKE '${PORTAL_SITE}%'`;
    const response = await api.request.get(`/services/data/v${api.apiVersion}/query`, { params: { q: soql } });
    if (response.status() !== 200) {
        throw new Error(`Reading the portal site's address failed with HTTP ${response.status()}.`);
    }
    const rows = ((await response.json()) as { records: DomainSiteRow[] }).records.filter(
        (row) => !!row.Domain?.Domain && row.Domain.Domain.includes('.my.site.com')
    );
    // The Experience site (PW_Volunteer_Portal1) serves the portal and its /sf/api proxy; the plain
    // Salesforce Site of the same name answers Apex REST at services/apexrest directly.
    const experience = rows.find((row) => row.Site?.Name !== PORTAL_SITE);
    const plain = rows.find((row) => row.Site?.Name === PORTAL_SITE);
    const row = experience ?? plain;
    if (!row?.Domain) {
        throw new Error(`The org has no address for the ${PORTAL_SITE} site. Deploy force-app/portal first.`);
    }
    const prefix = (row.PathPrefix ?? '').replace(/^\/+|\/+$/g, '');
    const base = `https://${row.Domain.Domain}/${prefix ? `${prefix}/` : ''}${experience ? 'sf/api/' : ''}`;
    bases.set(api.instanceUrl, base);
    return base;
}

/** The site guest's view: posts to portal operations with no session and no Salesforce sign-in. */
export interface Guest {
    /** The request context on the site's address. */
    readonly request: APIRequestContext;
    /** Posts a portal operation, such as "provider-slots/getGiveLink", as the site guest. */
    post(path: string, body?: object): Promise<APIResponse>;
    dispose(): Promise<void>;
}

/** A request context on the portal site's address, sending nothing but JSON. */
export async function guestContext(request: APIRequest, api: OrgApi): Promise<Guest> {
    const context = await request.newContext({
        baseURL: await siteBase(api),
        extraHTTPHeaders: { Accept: 'application/json' }
    });
    return {
        request: context,
        post: (path, body = {}) => context.post(guestRest(path), { data: body }),
        dispose: () => context.dispose()
    };
}

/** A signed-in volunteer: every call carries the session key, which the script never sees. */
export interface PortalSession {
    readonly contactId: string;
    /** Posts a portal operation for this volunteer, adding "session" to the body. */
    post(path: string, body?: object): Promise<APIResponse>;
    /** Ends the session (PortalIdentity.signOut). */
    signOut(): Promise<void>;
}

/**
 * The Messaging double for sign-in: issues a challenge for the volunteer exactly as requestSignIn
 * stores it, and hands back the one-time link value instead of emailing it. Runs anonymous Apex as
 * the org admin; nothing is printed and the work folder is removed.
 */
export async function issueSignInLink(contactId: string, alias: string = orgAlias()): Promise<string> {
    if (!ID.test(contactId)) {
        throw new Error('portalSession needs a Contact Id.');
    }
    const code = [
        `Id contactId = '${contactId}';`,
        'Contact person = PW_IdentitySystem.contactsById(new Set<Id>{ contactId }).get(contactId);',
        "if (person == null || String.isBlank(person.Email)) { throw new IllegalArgumentException('no email'); }",
        'String emailDigest = PW_Digest.sha256Hex(PW_Digest.normalizeEmail(person.Email));',
        'PW_LoginChallengeDomain.Issued issued = PW_LoginChallengeDomain.issue(contactId, emailDigest);',
        'PW_IdentitySystem.saveChallenges(new List<PW_Login_Challenge__c>{ issued.challenge });',
        "System.debug(LoggingLevel.ERROR, 'PWLINK ' + issued.linkValue);"
    ].join('\n');
    const folder = mkdtempSync(join(tmpdir(), 'pw-portal-'));
    let output: string;
    try {
        const file = join(folder, 'issue.apex');
        writeFileSync(file, code);
        ({ stdout: output } = await run('sf', ['apex', 'run', '--file', file, '--target-org', alias, '--json'], {
            maxBuffer: 16 * 1024 * 1024,
            env: { ...process.env, FORCE_COLOR: '0', NO_COLOR: '1', SF_DISABLE_TELEMETRY: 'true' }
        }).catch((error: { stdout?: string }) => ({ stdout: error.stdout ?? '' })));
    } finally {
        rmSync(folder, { recursive: true, force: true });
    }
    const link = /\|PWLINK ([A-Za-z0-9_-]{20,})/.exec(output)?.[1];
    if (!link) {
        const reason = /"(?:compileProblem|exceptionMessage)"\s*:\s*"([^"]+)"/.exec(output)?.[1];
        throw new Error(
            `Could not issue a sign-in link for the volunteer${reason ? `: ${reason.slice(0, 200)}` : '.'}`
        );
    }
    return link;
}

/**
 * Signs a volunteer in to the portal (small org mode) and returns a session for portal calls. The
 * volunteer needs an email address. Uses the Messaging double above, then the real exchangeLink.
 * @param guest the site guest context (the guest fixture)
 * @param contactId the volunteer's Contact Id
 */
export async function portalSession(guest: Guest, contactId: string): Promise<PortalSession> {
    const linkKey = await issueSignInLink(contactId);
    const response = await guest.post('portal-identity/exchangeLink', { linkKey, deviceLabel: 'Regression script' });
    const text = await response.text();
    let sessionKey: string | undefined;
    try {
        sessionKey = (JSON.parse(text) as { sessionKey?: string }).sessionKey;
    } catch {
        sessionKey = undefined;
    }
    if (response.status() !== 200 || !sessionKey) {
        // The answer is a labeled error or HTML; neither holds the session, but keep only its key.
        const key = /"labelKey"\s*:\s*"([A-Za-z_]+)"/.exec(text)?.[1] ?? 'no session in the answer';
        throw new Error(`exchangeLink answered HTTP ${response.status()} (${key}).`);
    }
    const session = sessionKey;
    return {
        contactId,
        post: (path, body = {}) => guest.post(path, { ...body, session }),
        async signOut() {
            await guest.post('portal-identity/signOut', { session });
        }
    };
}
