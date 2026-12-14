// Helpers for ASG-005's regression scripts (API and UI): A47's calendar link, through the portal REST
// resource as Ana would call it. The runner's admin makes
// a volunteer and gives her a portal session with Sign-In Type "Magic Link" (the sign-in steps belong to
// IDN-001): a random value made here, of which only the SHA-256 is saved, through Apex as the admin.
// The session goes only in the POST body and is never printed. The feed fields are Apex-only, so the
// checks on Ana's Contact run as Apex that throws when a check fails.

import { createHash, randomBytes } from 'node:crypto';
import { apexRest, expect } from '../../lib/fixtures.ts';
import type { OrgApi } from '../../../journeys/lib/org-auth.ts';

export interface FeedLink {
    feedOn: boolean;
    feedUrl: string | null;
    createdOn: string | null;
}

export const sha256Hex = (value: string): string => createHash('sha256').update(value, 'utf8').digest('hex');

/** Runs Apex as the runner's admin through the Tooling API; an Apex exception fails the test. */
export async function runApex(api: OrgApi, body: string): Promise<void> {
    const response = await api.request.get(`/services/data/v${api.apiVersion}/tooling/executeAnonymous`, {
        params: { anonymousBody: body }
    });
    expect(response.status(), 'The Apex runs').toBe(200);
    const result = (await response.json()) as { success: boolean; compileProblem?: string; exceptionMessage?: string };
    expect(result.compileProblem ?? result.exceptionMessage ?? '', 'No Apex error').toBe('');
    expect(result.success).toBe(true);
}

/** A new volunteer "Ana Ruiz" with an email of her own, signed in to the portal. */
export async function signedInVolunteer(api: OrgApi): Promise<{ contactId: string; session: string }> {
    const email = `ana.ruiz.${Date.now()}.${randomBytes(3).toString('hex')}@example.org`;
    const made = await api.request.post(`/services/data/v${api.apiVersion}/sobjects/Contact`, {
        data: { FirstName: 'Ana', LastName: 'Ruiz', Email: email }
    });
    expect(made.status(), `Contact saved: ${(await made.text()).slice(0, 300)}`).toBe(201);
    const contactId = ((await made.json()) as { id: string }).id;
    const session = randomBytes(32).toString('base64url');
    await runApex(
        api,
        [
            "SObject row = Schema.getGlobalDescribe().get('PW_Portal_Session__c').newSObject();",
            `row.put('PW_Contact__c', '${contactId}');`,
            `row.put('PW_Session_Digest__c', '${sha256Hex(session)}');`,
            "row.put('PW_Mode__c', 'Magic Link');",
            "row.put('PW_Expires_At__c', Datetime.now().addDays(1));",
            "row.put('PW_Last_Used_At__c', Datetime.now());",
            'Database.insert(row, AccessLevel.SYSTEM_MODE);'
        ].join('\n')
    );
    return { contactId, session };
}

/** Calls a Messaging operation as the portal does, with the session only in the POST body. */
export async function feedCall(api: OrgApi, operation: string, session: string): Promise<FeedLink> {
    const response = await api.request.post(apexRest(`messaging/${operation}`), { data: { session } });
    const text = await response.text();
    expect(response.status(), `${operation} answered: ${text.slice(0, 200)}`).toBe(200);
    return JSON.parse(text) as FeedLink;
}

/** Throws in Apex unless Ana's Contact holds this digest (or none) and this made-on day (or none). */
export function expectFeedFields(
    api: OrgApi,
    contactId: string,
    digest: string | null,
    madeOn: string | null
): Promise<void> {
    const want = (value: string | null) => (value === null ? 'null' : `'${value}'`);
    return runApex(
        api,
        [
            'Contact person = (Contact) Database.queryWithBinds(',
            "    'SELECT PW_Calendar_Feed_Digest__c, PW_Calendar_Feed_Made_On__c FROM Contact WHERE Id = :contactId',",
            `    new Map<String, Object>{ 'contactId' => '${contactId}' }, AccessLevel.SYSTEM_MODE)[0];`,
            "Object digest = person.get('PW_Calendar_Feed_Digest__c');",
            "Object madeOn = person.get('PW_Calendar_Feed_Made_On__c');",
            `String wantMadeOn = ${want(madeOn)};`,
            `if (digest != ${want(digest)}) { throw new IllegalArgumentException('Calendar Feed Digest is not the one expected'); }`,
            "if ((madeOn == null ? null : String.valueOf((Date) madeOn)) != wantMadeOn) { throw new IllegalArgumentException('Calendar Feed Made On is ' + madeOn); }"
        ].join('\n')
    );
}

/** The key in a feed link: the last part of its path, without .ics. */
export function keyOf(feedUrl: string): string {
    return new URL(feedUrl).pathname
        .split('/')
        .pop()!
        .replace(/\.ics$/, '');
}

export async function feedStatus(api: OrgApi, feedUrl: string): Promise<number> {
    return (await api.anonymous.get(feedUrl)).status();
}

/** The portal site's address, such as https://<domain>/volunteer, from the org's DomainSite. */
export async function portalSite(api: OrgApi): Promise<string> {
    const response = await api.request.get(`/services/data/v${api.apiVersion}/query`, {
        params: {
            q: "SELECT Domain.Domain, PathPrefix FROM DomainSite WHERE Site.Name = 'PW_Volunteer_Portal' AND PathPrefix != null LIMIT 1"
        }
    });
    expect(response.status(), 'DomainSite query').toBe(200);
    const [row] = ((await response.json()) as { records: { Domain: { Domain: string }; PathPrefix: string }[] })
        .records;
    expect(row, 'The portal site is published').toBeTruthy();
    return `https://${row.Domain.Domain}${row.PathPrefix}`;
}
