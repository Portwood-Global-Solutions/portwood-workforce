// The scratch-org mailbox for regression scripts (MSG-014, A40).
//
// PW_EmailOutlet keeps Portwood email as Scratch Mail records instead of sending it, but only in a
// scratch org with force-app/scratch-only deployed and the Portwood Scratch Mailbox switch on. Its
// REST resource, PW_ScratchMailbox, answers only a user with Modify All Data, so every call here runs
// as the org admin.
//
// - mailboxOn(api) and mailboxOff(api) flip the switch. The runner (scripts/ci/regression.ts) turns it
//   on before the scripts and off after, in a finally, through mailboxSwitch(alias, on).
// - takeMail(api, address) waits up to 60 seconds for the newest mail to that address, deletes it,
//   and answers its body. The body may hold a sign-in code and link: it lives only in memory, and no
//   message or error here ever includes it.

import { spawnSync } from 'node:child_process';

/** The Apex REST path of the scratch mailbox, relative to the org's instance. */
export const MAILBOX_PATH = '/services/apexrest/portwood/scratch/mailbox';
const WAIT_MS = 60_000;
const POLL_MS = 2_000;

/** The part of a Playwright response the mailbox reads. */
interface MailboxResponse {
    status(): number;
    json(): Promise<unknown>;
}

/** The part of the admin's request context the mailbox uses (OrgApi['request']). */
export interface MailboxApi {
    request: {
        post(url: string, options: { data: object }): Promise<MailboxResponse>;
        delete(url: string, options: { params: Record<string, string> }): Promise<MailboxResponse>;
    };
}

/** Timing for takeMail; tests shorten it. */
export interface TakeOptions {
    waitMs?: number;
    pollMs?: number;
    sleep?: (ms: number) => Promise<void>;
}

async function setSwitch(api: MailboxApi, on: boolean): Promise<boolean> {
    const response = await api.request.post(MAILBOX_PATH, { data: { on } });
    if (response.status() === 404) {
        return false;
    }
    if (response.status() !== 200) {
        throw new Error(`The scratch mailbox switch answered HTTP ${response.status()}.`);
    }
    return true;
}

/**
 * Turns the scratch mailbox on, so Portwood email is kept, not sent.
 * @returns false when the org has no scratch mailbox (force-app/scratch-only is not deployed)
 */
export function mailboxOn(api: MailboxApi): Promise<boolean> {
    return setSwitch(api, true);
}

/**
 * Turns the scratch mailbox off, so Portwood email goes out again.
 * @returns false when the org has no scratch mailbox
 */
export function mailboxOff(api: MailboxApi): Promise<boolean> {
    return setSwitch(api, false);
}

/**
 * Flips the switch from the runner, through the Salesforce CLI, as the org's admin. Prints nothing.
 * @returns false when the org has no scratch mailbox or the call failed
 */
export function mailboxSwitch(alias: string, on: boolean): boolean {
    const run = spawnSync(
        'sf',
        [
            'api',
            'request',
            'rest',
            MAILBOX_PATH,
            '--method',
            'POST',
            '--body',
            JSON.stringify({ on }),
            '--target-org',
            alias
        ],
        { encoding: 'utf8', env: { ...process.env, FORCE_COLOR: '0', SF_DISABLE_AUTOUPDATE: 'true' } }
    );
    return run.status === 0 && new RegExp(`"on"\\s*:\\s*${on}`).test(run.stdout ?? '');
}

const pause = (ms: number): Promise<void> => new Promise((done) => setTimeout(done, ms));

/**
 * Waits for the newest mail to an address, deletes it, and answers its body, in memory only.
 * @param api the admin's request context
 * @param address the address the mail was sent to
 * @throws when no mail arrives in time; the error never holds a body
 */
export async function takeMail(api: MailboxApi, address: string, options: TakeOptions = {}): Promise<string> {
    const waitMs = options.waitMs ?? WAIT_MS;
    const pollMs = options.pollMs ?? POLL_MS;
    const sleep = options.sleep ?? pause;
    const deadline = Date.now() + waitMs;
    for (;;) {
        const response = await api.request.delete(MAILBOX_PATH, { params: { to: address } });
        if (response.status() === 200) {
            const body = ((await response.json()) as { body?: unknown }).body;
            if (typeof body !== 'string') {
                throw new Error('The scratch mailbox answered a mail with no body.');
            }
            return body;
        }
        if (response.status() !== 404) {
            throw new Error(
                `The scratch mailbox answered HTTP ${response.status()}. Is force-app/scratch-only deployed?`
            );
        }
        if (Date.now() + pollMs > deadline) {
            throw new Error(
                `No mail reached the scratch mailbox in ${Math.round(waitMs / 1000)} seconds. Is the mailbox on?`
            );
        }
        await sleep(pollMs);
    }
}

/**
 * The one-time link value in a sign-in email: the "link" value in the sign-in address's fragment.
 * @throws when the mail holds no sign-in link; the error never holds the mail
 */
export function signInLinkFrom(body: string): string {
    const link = /#link=([A-Za-z0-9_-]{20,})/.exec(body)?.[1];
    if (!link) {
        throw new Error('The sign-in mail holds no sign-in link.');
    }
    return link;
}
