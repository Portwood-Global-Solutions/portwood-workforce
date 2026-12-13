/**
 * M0 red team: live attacks on guest sign-in (PW_MagicLinkService, PW_IdentityResolver,
 * PW_RateLimiter) through the portal site, as the site guest user.
 *
 * Tests named [RT-nn] reproduce an open finding in docs/security/m0-red-team.md. Each asserts
 * the secure behavior, so it FAILS until the finding is fixed, then stays as a regression test.
 * Tests named [guard] are attacks that were tried and held; they must keep passing. A test that
 * waits for a card's feature is test.todo, tagged @card:<ID>; nothing is skipped any other way
 * (tests/security/README.md).
 *
 * Run (after the setup in docs/security/m0-red-team.md):
 *   PW_SITE_URL=... PW_TARGET_ORG=... node --test --test-concurrency=1 tests/security/api/
 */
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { test } from 'node:test';
import {
    adminApex,
    adminApexWhileBusy,
    apexRest,
    countChallenges,
    createVolunteer,
    createVolunteers,
    emailUse,
    median,
    postJson,
    resetRateLimits,
    runTag,
    seedChallenge,
    seedSession,
    signIn,
    siteUrl
} from './lib.ts';

const CODE_CHECKS_PER_WINDOW = 10;
const IP_REQUESTS_PER_WINDOW = 30;

/** Swaps each "s" for U+017F (long s) and each "i" for U+0131 (dotless i) in the local part. */
function foldVariant(email: string): string {
    const [local, domain] = email.split('@');
    return `${local.replace(/s/g, 'ſ').replace(/i/g, 'ı')}@${domain}`;
}

const wrongCode = (n: number): string => String(10000000 + n);

test('[RT-01] code checks must be limited per source, not only per address', async () => {
    resetRateLimits();
    const tag = runTag();
    const addresses = Array.from({ length: 12 }, (_, i) => `nobody${i}.${tag}@example.com`);
    let evaluated = 0;
    let limited = 0;
    await Promise.all(
        addresses.map(async (email) => {
            for (let i = 0; i < CODE_CHECKS_PER_WINDOW; i++) {
                const answer = await signIn('code', { email, code: wrongCode(i) });
                if (answer.status === 429) {
                    limited++;
                } else if (answer.status < 500) {
                    evaluated++;
                }
            }
        })
    );
    assert.ok(
        evaluated <= IP_REQUESTS_PER_WINDOW,
        `one IP address had ${evaluated} codes checked across ${addresses.length} addresses in one window (${limited} refused)`
    );
});

test('[RT-01] a new sign-in request must retire the older open challenges for that volunteer', async () => {
    resetRateLimits();
    const volunteer = createVolunteer(`retire.${runTag()}@example.com`);
    assert.equal((await signIn('request', { email: volunteer.email })).status, 200);
    assert.equal((await signIn('request', { email: volunteer.email })).status, 200);
    const open = countChallenges(volunteer.contactId, true);
    assert.equal(open, 1, `${open} codes are live at once, and every guess is checked against all of them`);
});

test('[RT-02] a session must not follow a merged duplicate Contact onto the surviving record', async () => {
    const tag = runTag();
    const victim = createVolunteer(`victim.${tag}@example.com`);
    const duplicate = createVolunteer(`attacker.${tag}@example.com`);
    const { sessionValue } = seedSession(duplicate.contactId);
    assert.equal((await signIn('whoami', { token: sessionValue })).body.contactId, duplicate.contactId);

    adminApex(`Database.merge(new Contact(Id = '${victim.contactId}'), '${duplicate.contactId}');`);

    const after = await signIn('whoami', { token: sessionValue });
    assert.notEqual(
        after.body.contactId,
        victim.contactId,
        "the duplicate's session now signs in as the surviving volunteer"
    );
    assert.equal(after.status, 401);
});

test("[RT-02] changing a volunteer's email address must end their portal sessions", async () => {
    const volunteer = createVolunteer(`moved.${runTag()}@example.com`);
    const { sessionValue } = seedSession(volunteer.contactId);
    assert.equal((await signIn('whoami', { token: sessionValue })).status, 200);
    adminApex(`update new Contact(Id = '${volunteer.contactId}', Email = 'new.${runTag()}@example.com');`);
    assert.equal(
        (await signIn('whoami', { token: sessionValue })).status,
        401,
        'the old session still works after the email change'
    );
});

test('[RT-03] the sign-in email for a known volunteer must be sent', async () => {
    resetRateLimits();
    const volunteer = createVolunteer(`mail.${runTag()}@example.com`);
    const before = emailUse();
    assert.ok(
        before.max - before.used >= 1,
        "the org's daily email allowance is already used up, so this run cannot show an email was sent; rerun in a fresh org or tomorrow"
    );
    assert.equal((await signIn('request', { email: volunteer.email })).status, 200);
    let job: { Status: string; ExtendedStatus: string | null } | undefined;
    let after = before;
    for (let attempt = 0; attempt < 10; attempt++) {
        await new Promise((resolve) => setTimeout(resolve, 4000));
        [job] = adminApex(
            `AsyncApexJob j = [SELECT Status, ExtendedStatus FROM AsyncApexJob WHERE ApexClass.Name = 'PW_MagicLinkEmailJob' ORDER BY CreatedDate DESC LIMIT 1];\n` +
                `System.debug(LoggingLevel.ERROR, 'OUT ' + JSON.serialize(j));`
        ) as Array<{ Status: string; ExtendedStatus: string | null }>;
        after = emailUse();
        if (job.Status === 'Failed' || (job.Status === 'Completed' && after.used > before.used)) {
            break;
        }
    }
    assert.equal(
        job?.Status,
        'Completed',
        `the sign-in email job ended ${job?.Status}: ${job?.ExtendedStatus?.replace(/[0-9a-zA-Z]{15,18}/g, '<id>')}`
    );
    // A job that completes but skips the send (labels missing, no portal address, a cap) is still a failure.
    assert.ok(after.used > before.used, 'the sign-in email job completed but no email was sent');
    assert.equal(after.jobLogs, before.jobLogs, 'the sign-in email job logged a problem instead of sending');
});

test('[RT-04] staff must not be able to read a live sign-in code back out of its digest', async () => {
    resetRateLimits();
    const volunteer = createVolunteer(`insider.${runTag()}@example.com`);
    assert.equal((await signIn('request', { email: volunteer.email })).status, 200);

    // A Portwood Admin (here: the admin, in user mode) reads the challenge as a report or list view would.
    let row: { email: string; code: string } | undefined;
    try {
        [row] = adminApex(
            `PW_Login_Challenge__c c = [SELECT PW_Email_Digest__c, PW_Otp_Digest__c FROM PW_Login_Challenge__c WHERE PW_Contact__c = '${volunteer.contactId}' WITH USER_MODE ORDER BY CreatedDate DESC LIMIT 1];\n` +
                `System.debug(LoggingLevel.ERROR, 'OUT ' + JSON.serialize(new Map<String, String>{ 'email' => c.PW_Email_Digest__c, 'code' => c.PW_Otp_Digest__c }));`
        ) as Array<{ email: string; code: string }>;
    } catch {
        row = undefined; // the field is not readable: the secure outcome
    }
    // With nothing readable there is nothing to reverse, and the empty code below cannot sign in.
    const emailDigest = row?.email ?? '';
    const codeDigest = row?.code ?? '';
    const started = performance.now();
    let recovered = '';
    for (let n = 0; codeDigest && n < 100_000_000 && !recovered; n++) {
        const code = String(n).padStart(8, '0');
        if (createHash('sha256').update(`${emailDigest}:${code}`).digest('hex') === codeDigest) {
            recovered = code;
        }
    }
    const seconds = ((performance.now() - started) / 1000).toFixed(1);
    const exchange = await signIn('code', { email: volunteer.email, code: recovered });
    assert.notEqual(
        exchange.body.ok,
        true,
        `the code digest was reversed offline in ${seconds} s and signed in as the volunteer`
    );
});

test('[RT-05] the guest user must be able to write to the error log', async () => {
    // Logs through PW_ErrorLog as the guest, the way every guest endpoint logs, then looks for the
    // row. (The guest still may not publish the event itself: PW_Guest grants no object access.)
    const tag = runTag();
    const answer = await postJson<{ ok: boolean; error: string | null }>('/pw/redteam/signin/log', { tag });
    assert.equal(answer.body.ok, true, `guest error log dropped: ${answer.body.error}`);
    let rows = 0;
    for (let attempt = 0; attempt < 10 && rows === 0; attempt++) {
        [rows] = adminApex(
            `Integer n = 0;\n` +
                `for (PW_Error_Log__c l : [SELECT PW_Message__c FROM PW_Error_Log__c WHERE PW_Source__c = 'PW_RedTeamSignInResource' ORDER BY CreatedDate DESC LIMIT 200]) {\n` +
                `  n += l.PW_Message__c == 'guest log check ${tag}' ? 1 : 0;\n}\n` +
                `System.debug(LoggingLevel.ERROR, 'OUT ' + n);`
        ) as number[];
        if (rows === 0) {
            await new Promise((resolve) => setTimeout(resolve, 2000));
        }
    }
    assert.equal(rows, 1, 'the error logged by the site guest user never reached PW_Error_Log__c');
});

// The two [RT-06] scripts wait for the real login resource (card POR-001): test.todo runs them and
// reports the result, but a failure does not fail the run. tests/security/README.md has the rule.
test.todo('[RT-06] the large org mode login endpoint must rate-limit repeated failures @card:POR-001', async () => {
    const path = process.env.PW_LOGIN_PATH ?? '/pw/spike/login';
    const username = `nobody.${runTag()}@example.com`;
    const statuses: number[] = [];
    for (let i = 0; i < 12; i++) {
        statuses.push((await postJson(path, { username, password: `wrong-${i}-${runTag()}` })).status);
    }
    assert.ok(
        statuses.includes(429),
        `12 failed logins for one username from one IP all answered ${[...new Set(statuses)].join(',')}`
    );
});

test.todo(
    '[RT-06] the large org mode login endpoint must not hand a frontdoor URL to page script @card:POR-001',
    async () => {
        // Rules in docs/decisions/0001-portal-framework.md, follow-up F1. The real login resource must
        // answer every attempt without a frontdoor URL in its body and with Cache-Control: no-store;
        // a success redirects with 303 and Location instead. Only failures can be checked without a
        // portal user's password, so this checks the failure answer.
        const path = process.env.PW_LOGIN_PATH ?? '/pw/spike/login';
        const response = await fetch(apexRest(path), {
            method: 'POST',
            redirect: 'manual',
            headers: { 'Content-Type': 'application/json', Accept: 'application/json' },
            body: JSON.stringify({ username: `nobody.${runTag()}@example.com`, password: `wrong-${runTag()}` })
        });
        const text = await response.text();
        assert.ok(!/frontdoor|redirectUrl|sid=/i.test(text), 'the login answer carries a session-starting URL');
        assert.match(
            response.headers.get('cache-control') ?? '',
            /no-store/,
            'the login answer may be cached (Cache-Control lacks no-store)'
        );
    }
);

test('[RT-08] the sign-in link base must be a page the portal serves', async () => {
    // The harness returns PW_MagicLinkService.signInUrl(...) as built in guest Apex, before the fragment.
    const page = await signIn('page', {});
    assert.ok(page.body.signInPage, 'guest Apex could not build a sign-in link');
    const link = page.body.signInPage;
    const response = await fetch(link, { redirect: 'manual' });
    assert.equal(
        response.status,
        200,
        `the emailed link would open ${new URL(link).pathname}, which answers ${response.status}`
    );
    assert.ok(!link.includes('vforcesite') && !link.includes('.my.salesforce.com'), link);
});

test('[RT-09] concurrent first use of a rate-limit key must not fail with a server error', async () => {
    resetRateLimits();
    const email = `burst.${runTag()}@example.com`;
    const answers = await Promise.all(
        Array.from({ length: 10 }, (_, i) => signIn('code', { email, code: wrongCode(i) }))
    );
    const errors = answers.filter((answer) => answer.status >= 500);
    assert.equal(
        errors.length,
        0,
        `${errors.length} of 10 parallel requests failed with ${errors[0]?.text.slice(0, 160)}`
    );
});

// ---------------------------------------------------------------------------------------------
// Guards: attacks that were tried and held. These must keep passing.
// ---------------------------------------------------------------------------------------------

test('[RT-14] a flood of refused sign-in requests from one network must not slow sign-in from other networks', async () => {
    // Sign-in from other networks is timed in Apex as the admin, each with its own source IP, so it
    // shares no per-address or per-network row with the flood: only rows every request locks.
    resetRateLimits();
    const tag = runTag();
    const timeSignIn = async (n: number): Promise<number> => {
        const [ms] = (await adminApexWhileBusy(
            `Long started = System.currentTimeMillis();\n` +
                `try { PW_MagicLinkService.requestLink('elsewhere.${tag}.${n}@example.com', '198.51.100.${200 + n}'); } catch (Exception e) { System.debug(LoggingLevel.ERROR, 'OUT 999999'); }\n` +
                `System.debug(LoggingLevel.ERROR, 'OUT ' + (System.currentTimeMillis() - started));`
        )) as number[];
        return ms ?? Number.POSITIVE_INFINITY;
    };
    const quiet = [await timeSignIn(0), await timeSignIn(1), await timeSignIn(2)];
    let flooding = true;
    const flood = Array.from({ length: 40 }, async (_, worker) => {
        for (let n = 0; flooding; n++) {
            await signIn('request', { email: `flood.${tag}.${worker}.${n}@example.com` }).catch(() => undefined);
        }
    });
    await new Promise((resolve) => setTimeout(resolve, 5000));
    const busy: number[] = [];
    for (let n = 3; n < 8; n++) {
        busy.push(await timeSignIn(n));
    }
    flooding = false;
    await Promise.all(flood);
    resetRateLimits();
    // Every sign-in elsewhere must still work, and none may wait much longer than in quiet times.
    assert.ok(
        Math.max(...busy) < median(quiet) + 500,
        `during one network's flood of refused requests, sign-in from other networks took ${busy.join(', ')} ms (999999: failed), against ${median(quiet)} ms before`
    );
});

test('[guard] a magic link works once; replaying it or its code afterwards fails', async () => {
    resetRateLimits();
    const volunteer = createVolunteer(`replay.${runTag()}@example.com`);
    const { link } = seedChallenge(volunteer.contactId, volunteer.email, '13579024');
    const first = await signIn('link', { link });
    assert.equal(first.body.ok, true);
    assert.match(first.body.sessionValue ?? '', /^[A-Za-z0-9_-]{43}$/);
    assert.notEqual((await signIn('link', { link })).body.ok, true, 'link replay');
    assert.notEqual(
        (await signIn('code', { email: volunteer.email, code: '13579024' })).body.ok,
        true,
        'code after link'
    );
});

test('[guard] a code that is not 8 digits is answered and counted like a wrong code (IDN-009)', async () => {
    resetRateLimits();
    const volunteer = createVolunteer(`length.${runTag()}@example.com`);
    seedChallenge(volunteer.contactId, volunteer.email, '24681357');
    const wrong = await signIn('code', { email: volunteer.email, code: '24681350' });
    for (const code of ['246813', '246813579', '2468135x']) {
        const answer = await signIn('code', { email: volunteer.email, code });
        assert.deepEqual(
            { status: answer.status, body: answer.body },
            { status: wrong.status, body: wrong.body },
            `the code ${code} is answered unlike a wrong code`
        );
    }
    const [tries] = adminApex(
        `System.debug(LoggingLevel.ERROR, 'OUT ' + [SELECT PW_Attempts__c FROM PW_Login_Challenge__c WHERE PW_Contact__c = '${volunteer.contactId}' ORDER BY CreatedDate DESC LIMIT 1].PW_Attempts__c);`
    ) as number[];
    assert.equal(tries, 4, 'a code that is not 8 digits did not use up a try on the volunteer code');
});

test('[guard] a Unicode look-alike of a volunteer address reaches no one', async () => {
    // SOQL matches U+017F (long s) and U+0131 (dotless i) to s and i, so the look-alike finds the
    // volunteer's Contact. requestLink must still treat it as an unknown address: no challenge for
    // the volunteer, no email. This holds today only because contactIdsByEmail keys its map on the
    // stored address; keep it that way (see docs/security/m0-red-team.md, note N1).
    resetRateLimits();
    const volunteer = createVolunteer(`jessica.sanders.${runTag()}@example.com`);
    const answer = await signIn('request', { email: foldVariant(volunteer.email) });
    assert.equal(answer.status, 200);
    const count = countChallenges(volunteer.contactId, false);
    assert.equal(count, 0, 'the look-alike address opened a sign-in challenge for the real volunteer');
});

test('[guard] parallel exchanges of one link issue exactly one session', async () => {
    const volunteer = createVolunteer(`race.${runTag()}@example.com`);
    const { link } = seedChallenge(volunteer.contactId, volunteer.email, '97531086');
    const answers = await Promise.all(Array.from({ length: 12 }, () => signIn('link', { link })));
    assert.equal(answers.filter((answer) => answer.body.ok).length, 1);
});

test('[guard] revoked, expired, and deleted-Contact sessions fail closed', async () => {
    const tag = runTag();
    const revoked = createVolunteer(`revoked.${tag}@example.com`);
    const revokedSession = seedSession(revoked.contactId).sessionValue;
    assert.equal((await signIn('whoami', { token: revokedSession })).status, 200);
    // Staff revoke through the service since RT-04 (no permission set may edit sessions).
    adminApex(`PW_MagicLinkService.revokeForContacts(new Set<Id>{ '${revoked.contactId}' });`);
    assert.equal((await signIn('whoami', { token: revokedSession })).status, 401, 'revoked');

    const expired = createVolunteer(`expired.${tag}@example.com`);
    const expiredSession = seedSession(expired.contactId, 1).sessionValue;
    adminApex(`PW_RedTeamSeed.expireSessions('${expired.contactId}');`);
    assert.equal((await signIn('whoami', { token: expiredSession })).status, 401, 'expired');

    const deleted = createVolunteer(`deleted.${tag}@example.com`);
    const deletedSession = seedSession(deleted.contactId).sessionValue;
    adminApex(`delete new Contact(Id = '${deleted.contactId}');`);
    assert.equal((await signIn('whoami', { token: deletedSession })).status, 401, 'deleted Contact');
});

test('[guard] missing, malformed, oversized, and injected tokens all get the same refusal', async () => {
    const tokens = [
        '',
        ' ',
        'A'.repeat(43),
        'not a token!',
        'x'.repeat(5000),
        "' OR PW_Revoked__c = false --",
        '<script>alert(1)</script>',
        null
    ];
    const bodies = new Set<string>();
    for (const token of tokens) {
        const answer = await signIn('whoami', { token });
        assert.equal(answer.status, 401, `token ${JSON.stringify(token)?.slice(0, 20)}`);
        bodies.add(answer.text);
    }
    assert.equal(bodies.size, 1);
});

test('[guard] known and unknown addresses get the same answer in the same time', async () => {
    const tag = runTag();
    const rounds = 14;
    const known = createVolunteers(Array.from({ length: rounds }, (_, i) => `known${i}.${tag}@example.com`));
    resetRateLimits();
    const knownMs: number[] = [];
    const unknownMs: number[] = [];
    const bodies = new Set<string>();
    for (let i = 0; i < rounds; i++) {
        const a = await signIn('request', { email: known[i] });
        const b = await signIn('request', { email: `unknown${i}.${tag}@example.com` });
        knownMs.push(a.ms);
        unknownMs.push(b.ms);
        bodies.add(`${a.status} ${a.text}`);
        bodies.add(`${b.status} ${b.text}`);
    }
    assert.equal(bodies.size, 1, [...bodies].join(' | '));
    const gap = Math.abs(median(knownMs) - median(unknownMs));
    assert.ok(gap < 40, `median known ${median(knownMs).toFixed(0)} ms vs unknown ${median(unknownMs).toFixed(0)} ms`);
});

test('[guard] the IP address guest Apex sees cannot be set by the client', async () => {
    const plain = await postJson<{ remoteAddress: string }>('/pw/redteam/probe', {});
    const spoofed = await postJson<{ remoteAddress: string; headers: Record<string, string | null> }>(
        '/pw/redteam/probe',
        {},
        {
            'X-Forwarded-For': '203.0.113.7',
            'True-Client-IP': '203.0.113.8',
            'X-Salesforce-SIP': '203.0.113.9',
            'X-Real-IP': '203.0.113.10',
            Forwarded: 'for=203.0.113.11'
        }
    );
    assert.equal(spoofed.body.remoteAddress, plain.body.remoteAddress, 'remoteAddress');
    assert.equal(spoofed.body.headers['X-Salesforce-SIP'], plain.body.remoteAddress, 'X-Salesforce-SIP');
    // X-Forwarded-For keeps what the client sent as its first entry: never read an IP from it.
    assert.ok(spoofed.body.headers['X-Forwarded-For']?.startsWith('203.0.113.7'));
});

test('[guard] the host sign-in links are built from cannot be set by the client', async () => {
    const plain = await postJson<{ siteBaseSecureUrl: string }>('/pw/redteam/probe', {});
    const poisoned = await postJson<{ siteBaseSecureUrl: string }>(
        '/pw/redteam/probe',
        {},
        { 'X-Forwarded-Host': 'evil.example.net' }
    );
    assert.equal(poisoned.body.siteBaseSecureUrl, plain.body.siteBaseSecureUrl);
    assert.ok(!poisoned.body.siteBaseSecureUrl.includes('evil'));
});

test('[guard] the guest cannot read sign-in records through the standard APIs', async () => {
    const base = `${siteUrl()}/sf/api/services/data/v67.0`;
    const reads = [
        `${base}/query?q=${encodeURIComponent('SELECT Id, PW_Session_Digest__c FROM PW_Portal_Session__c')}`,
        `${base}/query?q=${encodeURIComponent('SELECT Id, PW_Otp_Digest__c FROM PW_Login_Challenge__c')}`,
        `${base}/query?q=${encodeURIComponent('SELECT Id, PW_Pepper__c FROM PW_Identity_Setting__c')}`,
        `${base}/sobjects/PW_Login_Challenge__c/describe`,
        `${base}/ui-api/object-info/PW_Portal_Session__c`
    ];
    for (const url of reads) {
        const response = await fetch(url);
        const text = await response.text();
        assert.notEqual(response.status, 200, url.replace(siteUrl(), ''));
        assert.ok(
            !text.includes('PW_Session_Digest__c":"') &&
                !text.includes('PW_Otp_Digest__c":"') &&
                !text.includes('PW_Pepper__c":"')
        );
    }
    const graphql = await fetch(`${base}/graphql`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ query: 'query { uiapi { query { PW_Portal_Session__c { edges { node { Id } } } } } }' })
    });
    assert.ok(!(await graphql.text()).includes('"node"'));
});
