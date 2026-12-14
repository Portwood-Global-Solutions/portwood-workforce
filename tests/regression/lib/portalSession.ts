// Portal (guest) calls and portal sessions for the regression scripts (PLT-012, MSG-014).
//
// - siteBase(api) finds the portal's API root in the org (the Experience site's /sf/api proxy).
// - guestContext(request, api) is a request context on that address with no session at all, so a
//   call reaches a PW_Guest*Resource as the real site guest user, the way an outsider's would.
// - portalSession(guest, contactId) signs a volunteer in, small org mode, through the whole real path:
//   the site guest calls the public requestSignIn with the volunteer's address, the sign-in email job
//   hands the email to PW_EmailOutlet, which keeps it in the scratch mailbox (lib/mailbox.ts; the runner
//   turns the mailbox on), the script takes that mail as the admin, and trades its link through the
//   public exchangeLink as the site guest. No email leaves the org, so a script never uses the scratch
//   org's 15 emails a day.
//
// The session key stays inside the returned PortalSession: it is added to each call's body and never
// returned, printed, or written down. The mail and its one-time link live only in memory; the mail is
// deleted from the org as it is read.

import type { APIRequest, APIRequestContext, APIResponse } from '@playwright/test';
import type { OrgApi } from '../../journeys/lib/org-auth.ts';
import { signInLinkFrom, takeMail } from './mailbox.ts';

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
    /** The org admin's context the guest was made from, to read the volunteer and the mailbox. */
    readonly admin: OrgApi;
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
        admin: api,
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

/** The volunteer's email address, read as the admin. */
async function emailOf(api: OrgApi, contactId: string): Promise<string> {
    if (!ID.test(contactId)) {
        throw new Error('portalSession needs a Contact Id.');
    }
    const response = await api.request.get(`/services/data/v${api.apiVersion}/sobjects/Contact/${contactId}`, {
        params: { fields: 'Email' }
    });
    const email = response.status() === 200 ? ((await response.json()) as { Email?: string | null }).Email : null;
    if (!email) {
        throw new Error('portalSession needs a volunteer with an email address.');
    }
    return email.trim().toLowerCase();
}

/**
 * Signs a volunteer in to the portal (small org mode) and returns a session for portal calls. The
 * volunteer needs an email address, and the org the scratch mailbox, switched on (lib/mailbox.ts).
 * @param guest the site guest context (the guest fixture)
 * @param contactId the volunteer's Contact Id
 */
export async function portalSession(guest: Guest, contactId: string): Promise<PortalSession> {
    const email = await emailOf(guest.admin, contactId);
    const asked = await guest.post('portal-identity/requestSignIn', { request: { email } });
    if (asked.status() !== 200) {
        throw new Error(`requestSignIn answered HTTP ${asked.status()}.`);
    }
    const linkKey = signInLinkFrom(await takeMail(guest.admin, email));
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
