// Regression script for MSG-014 (API, through the Apex REST resources): One way out for Portwood email, and a scratch-org mailbox for regression scripts.
// Skeleton written by tools/generators/regression from the @card:MSG-014 scenarios in
// score/acceptance/msg.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).
//
// The runner turns the scratch mailbox on for the run (lib/mailbox.ts). The first scenario signs a
// volunteer in through the real requestSignIn and exchangeLink; the second turns the mailbox off for
// one sign-in email, which goes to the volunteer's example.org address (sample data never uses a real
// domain), and turns it back on in a finally. No mail body, code, or link is printed or attached.

import { readdirSync, readFileSync, statSync } from 'node:fs';
import { join } from 'node:path';
import { test, expect } from '../../lib/fixtures.ts';
import { MAILBOX_PATH, mailboxOff, mailboxOn } from '../../lib/mailbox.ts';
import { portalSession } from '../../lib/portalSession.ts';
import type { OrgApi } from '../../../journeys/lib/org-auth.ts';

const PACKAGED = ['force-app/core', 'force-app/portal', 'force-app/docgen-bridge', 'force-app/email-connectors'];
const SCRATCH_NAMES = ['PW_ScratchMailbox', 'PW_Scratch_Mail__c', 'PW_Scratch_Mailbox__c'];

interface Volunteer {
    Id: string;
    FirstName: string;
    LastName: string;
    Email: string;
}

function filesUnder(folder: string): string[] {
    let names: string[];
    try {
        names = readdirSync(folder);
    } catch {
        return [];
    }
    return names
        .filter((name) => name !== 'node_modules' && name !== 'dist')
        .flatMap((name) => {
            const path = join(folder, name);
            return statSync(path).isDirectory() ? filesUnder(path) : [path];
        });
}

async function volunteers(api: OrgApi, count: number): Promise<Volunteer[]> {
    const response = await api.request.get(`/services/data/v${api.apiVersion}/query`, {
        params: {
            q:
                "SELECT Id, FirstName, LastName, Email FROM Contact WHERE PW_Volunteer_Status__c = 'Active' " +
                `AND Email LIKE '%@example.org' ORDER BY CreatedDate DESC, Id LIMIT ${count}`
        }
    });
    expect(response.status()).toBe(200);
    const rows = ((await response.json()) as { records: Volunteer[] }).records;
    expect(rows.length, 'the sample data has active volunteers with example.org email').toBe(count);
    return rows;
}

async function emailsLeft(api: OrgApi): Promise<number> {
    const response = await api.request.get(`/services/data/v${api.apiVersion}/limits`);
    return ((await response.json()) as { SingleEmail: { Remaining: number } }).SingleEmail.Remaining;
}

/** Whether the scratch mailbox holds mail for an address; a found mail is deleted. */
async function mailFor(api: OrgApi, address: string): Promise<boolean> {
    const response = await api.request.delete(MAILBOX_PATH, { params: { to: address.toLowerCase() } });
    expect([200, 404]).toContain(response.status());
    return response.status() === 200;
}

test.describe('MSG-014 One way out for Portwood email, and a scratch-org mailbox for regression scripts', () => {
    test(
        'A regression script signs in through the real sign-in email @card:MSG-014',
        { tag: '@api' },
        async ({ orgApi, guest }) => {
            // Tags: @card:MSG-014 @api @guest @security
            // Given a scratch org with force-app/scratch-only deployed and the scratch mailbox on
            expect(await mailboxOn(orgApi), 'force-app/scratch-only is deployed').toBe(true);
            // And a volunteer "Ava Reed" with an email address
            const [ava, other] = await volunteers(orgApi, 2);
            const before = await emailsLeft(orgApi);
            // When a script calls PortalIdentity.requestSignIn for Ava's address as the site guest
            // Then the sign-in email is saved in the scratch mailbox, and the org's daily email count does not change
            // When the script takes that mail and trades its link through PortalIdentity.exchangeLink
            const session = await portalSession(guest, ava.Id);
            expect(await emailsLeft(orgApi)).toBe(before);
            // Then portwood/v1 calls made with the session act for "Ava Reed" only
            const who = await session.post('portal-identity/whoAmI');
            expect(who.status()).toBe(200);
            const me = (await who.json()) as { firstName?: string; lastName?: string };
            expect(me).toMatchObject({ firstName: ava.FirstName, lastName: ava.LastName });
            expect(`${me.firstName} ${me.lastName}`).not.toBe(`${other.FirstName} ${other.LastName}`);
            // And the mail is deleted, and no code, link, or mail body appears in the report or the console
            expect(await mailFor(orgApi, ava.Email)).toBe(false);
            await session.signOut();
        }
    );

    test(
        'Only a scratch org with the mailbox on keeps Portwood email from going out @card:MSG-014',
        { tag: '@api' },
        async ({ orgApi, guest }) => {
            // Tags: @card:MSG-014 @api @security
            const [, , ben] = await volunteers(orgApi, 3);
            // Given the scratch mailbox is off
            expect(await mailboxOff(orgApi), 'force-app/scratch-only is deployed').toBe(true);
            try {
                const before = await emailsLeft(orgApi);
                // When Portwood sends a sign-in email
                const asked = await guest.post('portal-identity/requestSignIn', { request: { email: ben.Email } });
                expect(asked.status()).toBe(200);
                // Then it goes out through Salesforce email, and nothing is saved in the scratch mailbox
                await expect.poll(() => emailsLeft(orgApi), { timeout: 60_000, intervals: [2_000] }).toBe(before - 1);
                expect(await mailFor(orgApi, ben.Email)).toBe(false);
            } finally {
                await mailboxOn(orgApi);
            }
            // And no file under force-app/core or force-app/portal calls Messaging.sendEmail except PW_EmailOutlet
            const apex = PACKAGED.flatMap(filesUnder).filter(
                (path) => path.endsWith('.cls') && !path.endsWith('Test.cls')
            );
            const senders = apex.filter((path) =>
                /Messaging\s*\.\s*(sendEmail|reserveSingleEmailCapacity)\s*\(/i.test(readFileSync(path, 'utf8'))
            );
            expect(senders.map((path) => path.split('/').pop())).toEqual(['PW_EmailOutlet.cls']);
            // And no packaged folder holds PW_ScratchMailbox, PW_Scratch_Mail__c, or PW_Scratch_Mailbox__c
            const scratchFiles = PACKAGED.flatMap(filesUnder).filter((path) =>
                SCRATCH_NAMES.some((name) => path.includes(name))
            );
            expect(scratchFiles).toEqual([]);
            const naming = PACKAGED.flatMap(filesUnder).filter((path) =>
                SCRATCH_NAMES.some((name) => readFileSync(path, 'latin1').includes(name))
            );
            // Only the outlet names the mailbox, to look it up in a scratch org.
            expect(naming.map((path) => path.split('/').pop()).sort()).toEqual(['PW_EmailOutlet.cls']);
        }
    );
});
