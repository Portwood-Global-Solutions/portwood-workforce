// Sender Address probe (MSG-015, A44). Scratch orgs only.
//
// Checks that the two users who send Portwood email without a Salesforce login can send from a
// verified organization-wide address set to Allow All Profiles:
// - the portal's site guest user, through the real sign-in email (requestSignIn), and
// - the Automated Process user, through a Portwood Sender Probe platform event (PW_SenderProbe in
//   force-app/scratch-only), as auto-approve's welcome email runs.
//
// It needs an address someone has already verified in that org (verifying mails a real inbox and
// needs a click, so this script never does it). It sets Sender Address in Portwood Settings to that
// address, turns the scratch mailbox off so the email really goes out, sends one email each way to
// example.org addresses, reads the outcome from the org, and then puts Sender Address and the
// mailbox back. It prints no address, subject, body, code, or link.
//
//   node scripts/probes/sender-address.ts --org <scratch alias> --address <verified address>
//
// Exit 0 when both users can send, 1 when either cannot, 2 when the probe could not run.

import { spawnSync } from 'node:child_process';
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { readArgs, sf, stringArg } from '../lib/common.ts';
import { mailboxSwitch } from '../../tests/regression/lib/mailbox.ts';

const SETTINGS_RECORD = 'PW_Settings.Default';
const SENDER_FIELD = 'PW_Sender_Email__c';
const WAIT_MS = 120_000;

interface QueryResult<T> {
    records: T[];
}

function query<T>(alias: string, soql: string): T[] {
    const result = sf<QueryResult<T>>(['data', 'query', '--target-org', alias, '--query', soql]);
    if (result.status !== 0 || !result.result) {
        throw new Error(`A query failed: ${result.message.slice(0, 200)}`);
    }
    return result.result.records;
}

function sleep(ms: number): void {
    Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, ms);
}

/** Replaces the Sender Address value in a PW_Settings record's XML. */
export function withSender(xml: string, address: string | null): string {
    const field = new RegExp(`\\s*<values>\\s*<field>${SENDER_FIELD}</field>[\\s\\S]*?</values>`);
    const without = xml.replace(field, '');
    if (!address) {
        return without;
    }
    const value = `\n    <values>\n        <field>${SENDER_FIELD}</field>\n        <value xsi:type="xsd:string">${address}</value>\n    </values>`;
    return without.replace(/\n<\/CustomMetadata>/, `${value}\n</CustomMetadata>`);
}

/**
 * Sets Sender Address in the org's Portwood Settings and answers the value it had, so it can be put
 * back. Retrieves the record and deploys it with only that value changed.
 */
export function setSenderAddress(alias: string, address: string | null): string | null {
    const folder = mkdtempSync(join(tmpdir(), 'pw-sender-'));
    try {
        const retrieved = sf([
            'project',
            'retrieve',
            'start',
            '--target-org',
            alias,
            '--metadata',
            `CustomMetadata:${SETTINGS_RECORD}`,
            '--target-metadata-dir',
            folder,
            '--unzip'
        ]);
        if (retrieved.status !== 0) {
            throw new Error(`Could not read Portwood Settings: ${retrieved.message.slice(0, 200)}`);
        }
        const root = join(folder, 'unpackaged', 'unpackaged');
        const file = join(root, 'customMetadata', `${SETTINGS_RECORD}.md`);
        const xml = readFileSync(file, 'utf8');
        const before =
            new RegExp(`<field>${SENDER_FIELD}</field>\\s*<value[^>]*>([^<]*)</value>`).exec(xml)?.[1] ?? null;
        writeFileSync(file, withSender(xml, address));
        const deployed = sf([
            'project',
            'deploy',
            'start',
            '--target-org',
            alias,
            '--metadata-dir',
            root,
            '--wait',
            '10'
        ]);
        if (deployed.status !== 0) {
            throw new Error(`Could not save Portwood Settings: ${deployed.message.slice(0, 200)}`);
        }
        return before;
    } finally {
        rmSync(folder, { recursive: true, force: true });
    }
}

function guestSignIn(alias: string, email: string): void {
    const rows = query<{ PathPrefix: string | null; Domain: { Domain: string } | null; Site: { Name: string } | null }>(
        alias,
        "SELECT PathPrefix, Domain.Domain, Site.Name FROM DomainSite WHERE Site.Name LIKE 'PW_Volunteer_Portal%'"
    ).filter((row) => row.Domain?.Domain.includes('.my.site.com'));
    const row = rows.find((one) => one.Site?.Name !== 'PW_Volunteer_Portal') ?? rows[0];
    if (!row?.Domain) {
        throw new Error('The org has no portal site. Deploy force-app/portal first.');
    }
    const prefix = (row.PathPrefix ?? '').replace(/^\/+|\/+$/g, '');
    const experience = row.Site?.Name !== 'PW_Volunteer_Portal';
    const url = `https://${row.Domain.Domain}/${prefix ? `${prefix}/` : ''}${experience ? 'sf/api/' : ''}services/apexrest/portwood/v1/portal-identity/requestSignIn`;
    const run = spawnSync(
        'curl',
        [
            '-s',
            '-o',
            '/dev/null',
            '-w',
            '%{http_code}',
            '-X',
            'POST',
            '-H',
            'Content-Type: application/json',
            '--data-binary',
            '@-',
            url
        ],
        { input: JSON.stringify({ request: { email } }), encoding: 'utf8' }
    );
    if (run.stdout !== '200') {
        throw new Error(`requestSignIn answered HTTP ${run.stdout}.`);
    }
}

function waitForLog(alias: string, source: string, since: string): string | null {
    const deadline = Date.now() + WAIT_MS;
    while (Date.now() < deadline) {
        const rows = query<{ PW_Message__c: string }>(
            alias,
            `SELECT PW_Message__c FROM PW_Error_Log__c WHERE PW_Source__c = '${source}' AND CreatedDate >= ${since} ORDER BY CreatedDate DESC LIMIT 1`
        );
        if (rows.length > 0) {
            return rows[0].PW_Message__c;
        }
        sleep(5_000);
    }
    return null;
}

function waitForSignInJob(alias: string, since: string): string {
    const deadline = Date.now() + WAIT_MS;
    while (Date.now() < deadline) {
        const jobs = query<{ Status: string }>(
            alias,
            `SELECT Status FROM AsyncApexJob WHERE ApexClass.Name = 'PW_MagicLinkEmailJob' AND CreatedDate >= ${since} ORDER BY CreatedDate DESC LIMIT 1`
        );
        if (jobs[0] && ['Completed', 'Failed', 'Aborted'].includes(jobs[0].Status)) {
            return jobs[0].Status;
        }
        sleep(5_000);
    }
    return 'not finished';
}

function main(): number {
    const args = readArgs(process.argv.slice(2));
    const alias = stringArg(args, 'org');
    const address = stringArg(args, 'address');
    if (!alias || !address) {
        process.stderr.write(
            'Usage: node scripts/probes/sender-address.ts --org <scratch alias> --address <verified address>\n'
        );
        return 2;
    }
    const [org] = query<{ IsSandbox: boolean; TrialExpirationDate: string | null }>(
        alias,
        'SELECT IsSandbox, TrialExpirationDate FROM Organization'
    );
    if (!org?.IsSandbox || !org.TrialExpirationDate) {
        process.stderr.write('This probe runs only in a scratch org.\n');
        return 2;
    }
    const [sender] = query<{ IsVerified: boolean; IsAllowAllProfiles: boolean }>(
        alias,
        `SELECT IsVerified, IsAllowAllProfiles FROM OrgWideEmailAddress WHERE Address = '${address.replace(/'/g, '')}' LIMIT 1`
    );
    if (!sender?.IsVerified || !sender.IsAllowAllProfiles) {
        process.stderr.write(
            'That address is not a verified organization-wide address set to Allow All Profiles in this org. Verify it first (Setup, Organization-Wide Addresses).\n'
        );
        return 2;
    }
    if (query(alias, "SELECT Id FROM ApexClass WHERE Name = 'PW_SenderProbe'").length === 0) {
        process.stderr.write('Deploy force-app/scratch-only first.\n');
        return 2;
    }
    const [volunteer] = query<{ Email: string }>(
        alias,
        "SELECT Email FROM Contact WHERE PW_Volunteer_Status__c = 'Active' AND Email LIKE '%@example.org' LIMIT 1"
    );
    if (!volunteer) {
        process.stderr.write('Load the sample data first (npm run seed).\n');
        return 2;
    }
    const before = setSenderAddress(alias, address);
    mailboxSwitch(alias, false);
    let ok: boolean;
    try {
        const since = new Date(Date.now() - 5_000).toISOString().replace(/\.\d+Z$/, 'Z');
        guestSignIn(alias, volunteer.Email);
        const status = waitForSignInJob(alias, since);
        const refused = waitForLog(alias, 'PW_MagicLinkEmailJob.execute', since);
        const guestOk = status === 'Completed' && refused === null;
        process.stdout.write(
            `Site guest (sign-in email): ${guestOk ? 'sent' : `not sent (job ${status}${refused ? `, ${refused}` : ''})`}\n`
        );

        const published = sf([
            'api',
            'request',
            'rest',
            '/services/data/v67.0/sobjects/PW_Sender_Probe__e',
            '--method',
            'POST',
            '--body',
            JSON.stringify({ PW_To__c: 'sender-probe@example.org' }),
            '--target-org',
            alias
        ]);
        const outcome = published.status === 0 ? waitForLog(alias, 'PW_SenderProbe', since) : null;
        const automatedOk = outcome?.startsWith('sent') === true;
        process.stdout.write(
            `Automated Process (welcome email): ${automatedOk ? 'sent' : `not sent (${outcome ?? 'no outcome'})`}\n`
        );
        ok = guestOk && automatedOk;
    } finally {
        setSenderAddress(alias, before);
        // The regression runner turns the mailbox on for its own runs.
        mailboxSwitch(alias, false);
    }
    process.stdout.write(
        ok
            ? 'Both users can send from the Sender Address.\n'
            : 'At least one user cannot send from the Sender Address.\n'
    );
    return ok ? 0 : 1;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
    try {
        process.exitCode = main();
    } catch (error) {
        process.stderr.write(`${(error as Error).message}\n`);
        process.exitCode = 2;
    }
}
