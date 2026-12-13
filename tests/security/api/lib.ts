/**
 * Shared helpers for the guest security scripts in tests/security/api.
 *
 * They run against a throwaway scratch org that holds the platform identity classes, the
 * portal site, and the red team harness (tests/security/harness). See docs/security/m0-red-team.md
 * for the setup. Nothing here is mocked: every call goes through the site's API proxy as the
 * site guest user, the way an outsider would.
 *
 * Environment:
 *   PW_SITE_URL    the site home without a trailing slash, for example https://<my-domain>.my.site.com/volunteer
 *   PW_TARGET_ORG  the sf CLI alias of the same scratch org (used only to seed records as an admin)
 */
import { execFile, execFileSync } from 'node:child_process';
import { mkdtempSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { promisify } from 'node:util';

export function required(name: string): string {
    const value = process.env[name];
    if (!value) {
        throw new Error(`Set ${name} before running the security scripts.`);
    }
    return value;
}

export const siteUrl = (): string => required('PW_SITE_URL').replace(/\/+$/, '');

/** Apex REST through the site's API proxy, the path the React portal uses. */
export const apexRest = (path: string): string => `${siteUrl()}/sf/api/services/apexrest${path}`;

export interface Answer<T> {
    status: number;
    body: T;
    text: string;
    ms: number;
}

/** POSTs JSON as the site guest user and returns the status, parsed body, and wall time. */
export async function postJson<T>(
    path: string,
    body: unknown,
    headers: Record<string, string> = {}
): Promise<Answer<T>> {
    const started = performance.now();
    const response = await fetch(apexRest(path), {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', Accept: 'application/json', ...headers },
        body: JSON.stringify(body)
    });
    const text = await response.text();
    let parsed: T;
    try {
        parsed = JSON.parse(text) as T;
    } catch {
        parsed = {} as T;
    }
    return { status: response.status, body: parsed, text, ms: performance.now() - started };
}

/** What the harness sign-in resource answers. */
export interface SignIn {
    ok: boolean;
    sessionValue: string | null;
    contactId: string | null;
    error: string | null;
    signInPage?: string | null;
}

export const signIn = (
    action: 'request' | 'code' | 'link' | 'whoami' | 'page',
    body: unknown
): Promise<Answer<SignIn>> => postJson<SignIn>(`/pw/redteam/signin/${action}`, body);

/**
 * Runs anonymous Apex as the org admin and returns the values it printed with
 * `System.debug(LoggingLevel.ERROR, 'OUT ' + JSON.serialize(value))`.
 */
export function adminApex(code: string): unknown[] {
    const output = execFileSync(
        'sf',
        ['apex', 'run', '--file', apexFile(code), '--target-org', required('PW_TARGET_ORG')],
        {
            encoding: 'utf8',
            stdio: ['ignore', 'pipe', 'ignore']
        }
    );
    if (!output.includes('Executed successfully') && !output.includes('Compiled successfully')) {
        throw new Error(`Anonymous Apex failed:\n${output.slice(0, 2000)}`);
    }
    return printed(output);
}

/**
 * Like `adminApex`, but leaves the event loop free, so the script's own requests keep going while
 * it runs. Returns what was printed, or nothing when the run failed or the org refused it.
 */
export async function adminApexWhileBusy(code: string): Promise<unknown[]> {
    try {
        const { stdout } = await promisify(execFile)(
            'sf',
            ['apex', 'run', '--file', apexFile(code), '--target-org', required('PW_TARGET_ORG')],
            { encoding: 'utf8' }
        );
        return printed(stdout);
    } catch {
        return [];
    }
}

function apexFile(code: string): string {
    const file = join(mkdtempSync(join(tmpdir(), 'pw-redteam-')), 'run.apex');
    writeFileSync(file, code);
    return file;
}

function printed(output: string): unknown[] {
    return output
        .split('\n')
        .filter((line) => line.includes('|USER_DEBUG|') && line.includes('|OUT '))
        .map((line) => JSON.parse(line.slice(line.indexOf('|OUT ') + 5)) as unknown);
}

/** Clears every rate-limit bucket so one script cannot starve the next. Admin only. */
export function resetRateLimits(): void {
    adminApex('delete [SELECT Id FROM PW_Rate_Limit_Bucket__c];');
}

/** A unique tag for record names and addresses in one run. */
export const runTag = (): string => `${Date.now().toString(36)}${Math.floor(Math.random() * 1e6).toString(36)}`;

/** Creates a volunteer Contact as the admin and returns its Id and normalized address. */
export function createVolunteer(email: string): { contactId: string; email: string } {
    const [out] = adminApex(
        `Contact c = new Contact(FirstName = 'Red', LastName = 'Team', Email = '${email}');\n` +
            `insert c;\n` +
            `System.debug(LoggingLevel.ERROR, 'OUT ' + JSON.serialize(new Map<String, Object>{ 'contactId' => c.Id, 'email' => PW_Digest.normalizeEmail(c.Email) }));`
    ) as Array<{ contactId: string; email: string }>;
    return out;
}

/** Creates many volunteer Contacts in one admin call and returns their normalized addresses. */
export function createVolunteers(emails: string[]): string[] {
    const list = emails.map((email) => `'${email}'`).join(', ');
    const [out] = adminApex(
        `List<Contact> people = new List<Contact>();\n` +
            `for (String email : new List<String>{ ${list} }) { people.add(new Contact(FirstName = 'Red', LastName = 'Team', Email = email)); }\n` +
            `insert people;\n` +
            `List<String> emails = new List<String>();\nfor (Contact c : people) { emails.add(PW_Digest.normalizeEmail(c.Email)); }\n` +
            `System.debug(LoggingLevel.ERROR, 'OUT ' + JSON.serialize(emails));`
    ) as string[][];
    return out;
}

/**
 * Seeds an open login challenge with a known link value and code for a Contact, exactly as
 * PW_LoginChallengeDomain.issue would store it. Admin only; stands in for reading the email.
 * Goes through the harness class PW_RedTeamSeed: since RT-04 no permission set may create
 * challenges or read their digests, so anonymous Apex cannot write them itself.
 */
export function seedChallenge(contactId: string, email: string, code: string): { link: string } {
    const [out] = adminApex(
        `String link = PW_RedTeamSeed.challenge('${contactId}', '${email}', '${code}');\n` +
            `System.debug(LoggingLevel.ERROR, 'OUT ' + JSON.serialize(new Map<String, Object>{ 'link' => link }));`
    ) as Array<{ link: string }>;
    return out;
}

/** Seeds an active portal session with a known value for a Contact, through PW_RedTeamSeed. Admin only. */
export function seedSession(contactId: string, lastUsedDaysAgo = 0): { sessionValue: string } {
    const [out] = adminApex(
        `String value = PW_RedTeamSeed.session('${contactId}', ${lastUsedDaysAgo});\n` +
            `System.debug(LoggingLevel.ERROR, 'OUT ' + JSON.serialize(new Map<String, Object>{ 'sessionValue' => value }));`
    ) as Array<{ sessionValue: string }>;
    return out;
}

/** Counts a Contact's login challenges as the admin; with openOnly, only unconsumed, unexpired ones. */
export function countChallenges(contactId: string, openOnly: boolean): number {
    const filter = openOnly ? ' AND PW_Consumed__c = false AND PW_Expires_At__c > :System.now()' : '';
    const [count] = adminApex(
        `System.debug(LoggingLevel.ERROR, 'OUT ' + [SELECT COUNT() FROM PW_Login_Challenge__c WHERE PW_Contact__c = '${contactId}'${filter}]);`
    ) as number[];
    return count;
}

/**
 * The org's single-email use today, and how many sign-in email job problems are logged so far.
 * Admin only.
 */
export function emailUse(): { used: number; max: number; jobLogs: number } {
    const [out] = adminApex(
        `System.OrgLimit l = OrgLimits.getMap().get('SingleEmail');\n` +
            `Integer logs = [SELECT COUNT() FROM PW_Error_Log__c WHERE PW_Source__c LIKE 'PW_MagicLinkEmailJob%'];\n` +
            `System.debug(LoggingLevel.ERROR, 'OUT ' + JSON.serialize(new Map<String, Integer>{ 'used' => l.getValue(), 'max' => l.getLimit(), 'jobLogs' => logs }));`
    ) as Array<{ used: number; max: number; jobLogs: number }>;
    return out;
}

export function median(values: number[]): number {
    const sorted = [...values].sort((a, b) => a - b);
    return sorted[Math.floor(sorted.length / 2)];
}
