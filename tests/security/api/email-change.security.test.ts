/**
 * Red team, card IDN-008 (A13): live attacks on the portal email change through the portal site,
 * as the site guest user. saveMyProfile starts a change that the current address must approve
 * and the new address must verify; confirmEmailChange takes the emailed keys.
 *
 * Every test here is a [guard]: an attack that was tried and held, which must keep passing. The
 * scripts stand in for reading the approve and verify emails through the harness class
 * PW_RedTeamEmailChangeSeed, which gives an open change a key the script knows.
 *
 * Run (after the setup in docs/security/m0-red-team.md, with tests/security/harness deployed):
 *   PW_SITE_URL=... PW_TARGET_ORG=... node --test --test-concurrency=1 tests/security/api/
 */
import assert from 'node:assert/strict';
import { createHash, randomBytes } from 'node:crypto';
import { test } from 'node:test';
import {
    adminApex,
    apexRest,
    createVolunteer,
    createVolunteers,
    postJson,
    resetRateLimits,
    runTag,
    seedChallenge,
    seedSession,
    type Answer
} from './lib.ts';

const API = '/portwood/v1/portal-identity';
const CHANGES_PER_DAY = 5;

interface Failure {
    labelKey?: string;
    message?: string;
}

interface ProfileAnswer extends Failure {
    email?: string;
    messageKey?: string;
    pendingEmail?: string;
}

interface Inspection {
    changes: Array<{ stage: string; consumed: boolean; hasNewEmail: boolean }>;
    holding: { challenges: number; buckets: number; logs: number; messages: number; messagesWithConfirmLinks: number };
}

const sha256 = (value: string): string => createHash('sha256').update(value).digest('hex');
const randomKey = (): string => randomBytes(32).toString('base64url');

function saveEmail(session: string, email: string): Promise<Answer<ProfileAnswer>> {
    return postJson<ProfileAnswer>(`${API}/saveMyProfile`, {
        session,
        profile: { firstName: 'Red', lastName: 'Team', email, phone: '555-0100', preferredLanguage: 'en_US' }
    });
}

const confirm = (linkKey: unknown): Promise<Answer<Failure & { messageKey?: string }>> =>
    postJson(`${API}/confirmEmailChange`, { linkKey });

/** confirmEmailChange as a raw fetch, so two answers compare whole: status, body, and the headers that matter. */
async function confirmRaw(body: unknown, query = '', headers: Record<string, string> = {}): Promise<string> {
    const response = await fetch(`${apexRest(`${API}/confirmEmailChange`)}${query}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', Accept: 'application/json', ...headers },
        body: JSON.stringify(body)
    });
    return JSON.stringify({
        status: response.status,
        body: await response.text(),
        contentType: response.headers.get('content-type'),
        cacheControl: response.headers.get('cache-control')
    });
}

/** Opens an email change with a known key and sends no email (see PW_RedTeamEmailChangeSeed.open). */
function openChange(contactId: string, newEmail: string): string {
    const [key] = adminApex(
        `System.debug(LoggingLevel.ERROR, 'OUT ' + JSON.serialize(PW_RedTeamEmailChangeSeed.open('${contactId}', '${newEmail}')));`
    ) as string[];
    assert.ok(key, 'the email change was opened');
    return key;
}

/** Gives the Contact's open email change a key the script knows, as if it read the email. */
function rekey(contactId: string): string {
    const [key] = adminApex(
        `System.debug(LoggingLevel.ERROR, 'OUT ' + JSON.serialize(PW_RedTeamEmailChangeSeed.rekey('${contactId}')));`
    ) as string[];
    assert.ok(key, 'the Contact has an open email change');
    return key;
}

function expire(contactId: string): void {
    adminApex(`PW_RedTeamEmailChangeSeed.expire('${contactId}');`);
}

function inspect(contactId: string, values: string[]): Inspection {
    const list = values.map((value) => `'${value}'`).join(', ');
    const [out] = adminApex(
        `System.debug(LoggingLevel.ERROR, 'OUT ' + JSON.serialize(PW_RedTeamEmailChangeSeed.inspect('${contactId}', new List<String>{ ${list} })));`
    ) as Inspection[];
    return out;
}

function emailOf(contactId: string): string {
    const [email] = adminApex(
        `System.debug(LoggingLevel.ERROR, 'OUT ' + JSON.serialize([SELECT Email FROM Contact WHERE Id = '${contactId}'].Email));`
    ) as string[];
    return email;
}

function messagesTo(address: string): number {
    const [count] = adminApex(
        `System.debug(LoggingLevel.ERROR, 'OUT ' + [SELECT COUNT() FROM PW_Message__c WHERE PW_Email_Address__c = '${address}']);`
    ) as number[];
    return count;
}

/** A signed-in read: 200 while the session works, 401 once it has ended. */
const profileRead = (session: string) => postJson<Failure>(`${API}/getMyProfile`, { session });

test('[guard] a stolen session cannot move the account, or its sign-in emails, to another address', async () => {
    resetRateLimits();
    const tag = runTag();
    const victim = createVolunteer(`victim.${tag}@example.org`);
    const attacker = `attacker.${tag}@example.net`;
    const { sessionValue: stolen } = seedSession(victim.contactId);

    const saved = await saveEmail(stolen, attacker);
    assert.equal(saved.status, 200, saved.text);
    assert.equal(saved.body.email, victim.email, 'the answer still shows the victim email');
    assert.equal(saved.body.messageKey, 'myProfile.email.checkCurrent');
    assert.equal(emailOf(victim.contactId), victim.email, 'a stolen session alone changed the email');
    assert.equal(messagesTo(attacker), 0, 'something was sent to the attacker address');
    const [change] = inspect(victim.contactId, []).changes;
    assert.deepEqual(change, { stage: 'Awaiting Current', consumed: false, hasNewEmail: true });

    const made = [randomKey(), stolen, sha256(stolen), sha256(victim.email), randomKey().slice(0, 42)];
    const answers = new Set<string>();
    for (const key of made) {
        answers.add(await confirmRaw({ linkKey: key }));
    }
    const pending = rekey(victim.contactId);
    expire(victim.contactId);
    answers.add(await confirmRaw({ linkKey: pending }));
    assert.equal(answers.size, 1, `the attacker's keys got different answers: ${[...answers].join('\n')}`);
    assert.match([...answers][0], /PW_Error_Idn_Link_Expired/);
    assert.equal(emailOf(victim.contactId), victim.email, 'the email changed after the link expired');
    assert.equal((await profileRead(stolen)).status, 200, 'nothing else about the victim changed');
});

/** The volunteer whose change went through both emails, for the Message check after it. */
let emailedContactId = '';

test('[guard] the change needs both inboxes, ends every session, and leaves no key behind', async () => {
    resetRateLimits();
    const tag = runTag();
    const ana = createVolunteer(`ana.${tag}@example.org`);
    emailedContactId = ana.contactId;
    const newEmail = `ana.new.${tag}@example.net`;
    const laptop = seedSession(ana.contactId).sessionValue;
    const phone = seedSession(ana.contactId).sessionValue;

    assert.equal((await saveEmail(laptop, newEmail)).status, 200);
    const approveKey = rekey(ana.contactId);
    const approved = await confirm(approveKey);
    assert.equal(approved.status, 200, approved.text);
    assert.equal(approved.body.messageKey, 'myProfile.email.checkNew');
    assert.equal(emailOf(ana.contactId), ana.email, 'the current address alone changed the email');
    assert.equal(inspect(ana.contactId, []).changes[0].stage, 'Awaiting New');
    assert.equal((await confirm(approveKey)).body.labelKey, 'PW_Error_Idn_Link_Expired', 'the approve key works once');

    const verifyKey = rekey(ana.contactId);
    const verified = await confirm(verifyKey);
    assert.equal(verified.status, 200, verified.text);
    assert.equal(verified.body.messageKey, 'myProfile.email.changed');
    assert.equal(emailOf(ana.contactId), newEmail);
    for (const session of [laptop, phone]) {
        assert.equal((await profileRead(session)).status, 401, 'a session from before the change still works (RT-02)');
    }
    const after = inspect(ana.contactId, [approveKey, verifyKey]);
    assert.deepEqual(after.changes[0], { stage: 'Done', consumed: true, hasNewEmail: false });
    assert.deepEqual(
        { challenges: after.holding.challenges, buckets: after.holding.buckets, logs: after.holding.logs },
        { challenges: 0, buckets: 0, logs: 0 },
        'a raw key was stored'
    );
    assert.equal(after.holding.messages, 0, 'a Message holds a raw key');
});

// Open, for MSG-001: Messaging stores the rendered body of each templated send, so the approve and
// verify links (and their keys) stay readable in PW_Message__c.PW_Body__c after the email is sent.
// The card needs the key never to be in a Message. This fails until Messaging keeps no link keys
// in the Messages it logs; it stays as a regression test after that. It checks the change above,
// so the run sends no extra email.
test('[finding] a Message must not keep an emailed email change link (MSG-001) @card:IDN-008', () => {
    assert.ok(emailedContactId, 'the full email change above ran first');
    let found = 0;
    for (let attempt = 0; attempt < 5 && found === 0; attempt++) {
        found = inspect(emailedContactId, []).holding.messagesWithConfirmLinks;
    }
    assert.equal(found, 0, "the approve and verify emails' links, with their keys, are kept in Messages");
});

test('[guard] every failed email change link gets the same answer, and changes nothing', async () => {
    resetRateLimits();
    const tag = runTag();
    const [ana, ben, cy] = ['ana', 'ben', 'cy'].map((name) => createVolunteer(`${name}.${tag}@example.org`));
    const anaSession = seedSession(ana.contactId).sessionValue;
    const cySession = seedSession(cy.contactId).sessionValue;

    // Only the approve key's use and the newer change send email; the rest are opened directly.
    const usedKey = openChange(ana.contactId, `ana.new.${tag}@example.net`);
    assert.equal((await confirm(usedKey)).status, 200);
    const expiredKey = openChange(ben.contactId, `ben.new.${tag}@example.net`);
    expire(ben.contactId);
    const cancelledKey = openChange(cy.contactId, `cy.new.${tag}@example.net`);
    assert.equal((await saveEmail(cySession, `cy.other.${tag}@example.net`)).status, 200);
    const signInKey = seedChallenge(ana.contactId, ana.email, '12345678').link;
    const before = [ana, ben, cy].map((person) => inspect(person.contactId, []).changes);

    const tries: Record<string, unknown> = {
        'an unknown key': randomKey(),
        'the used approve key': usedKey,
        'a key 31 minutes old': expiredKey,
        'a key from a cancelled change': cancelledKey,
        'a sign-in link key': signInKey,
        'a blank key': '',
        'a key of 65 characters': `${randomKey()}${randomKey().slice(0, 22)}`
    };
    const answers = new Map<string, string>();
    for (const [name, key] of Object.entries(tries)) {
        answers.set(name, await confirmRaw({ linkKey: key }));
    }
    const distinct = new Set(answers.values());
    assert.equal(distinct.size, 1, `different answers: ${JSON.stringify(Object.fromEntries(answers), null, 2)}`);
    assert.match([...distinct][0], /"status":400/);
    assert.match([...distinct][0], /PW_Error_Idn_Link_Expired/);
    assert.deepEqual(
        [ana, ben, cy].map((person) => inspect(person.contactId, []).changes),
        before,
        'a failed link changed a Login Challenge'
    );
    for (const person of [ana, ben, cy]) {
        assert.equal(emailOf(person.contactId), person.email, 'a failed link changed an email');
    }
    assert.equal((await profileRead(anaSession)).status, 200, 'a failed link ended a session');
});

test('[guard] Email Taken answers are limited per person, so the profile cannot list who volunteers', async () => {
    resetRateLimits();
    const tag = runTag();
    const ana = createVolunteer(`ana.${tag}@example.org`);
    const others = createVolunteers(Array.from({ length: 6 }, (_, i) => `someone${i}.${tag}@example.org`));
    const { sessionValue } = seedSession(ana.contactId);

    const labels: Array<string | undefined> = [];
    for (const email of others) {
        labels.push((await saveEmail(sessionValue, email)).body.labelKey);
    }
    assert.deepEqual(labels, [
        ...Array.from({ length: CHANGES_PER_DAY }, () => 'PW_Error_Idn_Email_Taken'),
        'PW_Error_Rate_Limited'
    ]);
    const free = await saveEmail(sessionValue, `nobody.${tag}@example.net`);
    assert.equal(free.status, 429, 'past the limit a free address must answer like a taken one');
    assert.equal(free.body.labelKey, 'PW_Error_Rate_Limited');
    const after = inspect(ana.contactId, [ana.email, ...others]);
    assert.equal(after.holding.buckets, 0, 'a rate-limit row holds an address');
    assert.equal(after.changes.length, 0, 'a refused change was started');
    assert.equal(emailOf(ana.contactId), ana.email);
});

test('[guard] confirmEmailChange takes the key only from the POST body, and never signs anyone in', async () => {
    resetRateLimits();
    const tag = runTag();
    const ana = createVolunteer(`ana.${tag}@example.org`);
    const key = openChange(ana.contactId, `ana.new.${tag}@example.net`);

    const outside = await confirmRaw({}, `?linkKey=${key}`, { 'X-Link-Key': key });
    assert.equal(outside, await confirmRaw({ linkKey: randomKey() }), 'a key outside the body was used');
    const traded = await postJson<{ session?: string }>(`${API}/exchangeLink`, { linkKey: key });
    assert.notEqual(traded.status, 200, 'an email change key traded for a session');
    assert.equal(traded.body.session, undefined);
    assert.ok(!traded.text.includes(ana.contactId), 'the answer names the Contact');
    assert.equal((await confirm(key)).status, 200, 'the same key works from the body, so the tries above were fair');
});
