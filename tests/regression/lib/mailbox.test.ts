// Tests for the scratch mailbox helpers (MSG-014): takeMail deletes the mail it reads, answers the body
// only to its caller, and never puts a body in an error. Run by npm run test:regression-tools.

import { test } from 'node:test';
import assert from 'node:assert/strict';
import { MAILBOX_PATH, mailboxOff, mailboxOn, signInLinkFrom, takeMail, type MailboxApi } from './mailbox.ts';

const SECRET =
    'Your code is 1234 5678. Sign in: https://example.my.site.com/volunteer/sign-in#link=AbCdEfGhIjKlMnOpQrStUvWx';

interface Call {
    method: 'post' | 'delete';
    url: string;
    options: object;
}

function fakeApi(answers: Array<{ status: number; body?: object }>): { api: MailboxApi; calls: Call[] } {
    const calls: Call[] = [];
    const next = (method: Call['method'], url: string, options: object) => {
        calls.push({ method, url, options });
        const answer = answers.shift() ?? { status: 404 };
        return Promise.resolve({ status: () => answer.status, json: () => Promise.resolve(answer.body ?? {}) });
    };
    return {
        calls,
        api: {
            request: {
                post: (url, options) => next('post', url, options),
                delete: (url, options) => next('delete', url, options)
            }
        }
    };
}

const quick = { waitMs: 50, pollMs: 10, sleep: () => Promise.resolve() };

test('takeMail waits for the mail, deletes it, and answers its body', async () => {
    const { api, calls } = fakeApi([{ status: 404 }, { status: 404 }, { status: 200, body: { body: SECRET } }]);
    const body = await takeMail(api, 'ava.reed@example.com', { ...quick, waitMs: 60_000 });
    assert.equal(body, SECRET);
    assert.equal(calls.length, 3);
    for (const call of calls) {
        assert.equal(call.method, 'delete', 'every read deletes the mail it finds');
        assert.equal(call.url, MAILBOX_PATH);
        assert.deepEqual(call.options, { params: { to: 'ava.reed@example.com' } });
    }
});

test('takeMail gives up after its wait with an error that holds no mail', async () => {
    const { api } = fakeApi([]);
    await assert.rejects(takeMail(api, 'ava.reed@example.com', quick), (error: Error) => {
        assert.match(error.message, /No mail reached the scratch mailbox/);
        assert.doesNotMatch(error.message, /1234|link=/);
        return true;
    });
});

test('takeMail reports a refusal by status only', async () => {
    const { api } = fakeApi([{ status: 403, body: { message: SECRET } }]);
    await assert.rejects(takeMail(api, 'ava.reed@example.com', quick), (error: Error) => {
        assert.match(error.message, /HTTP 403/);
        assert.doesNotMatch(error.message, /1234|link=/);
        return true;
    });
});

test('signInLinkFrom reads the link value and never echoes the mail', () => {
    assert.equal(signInLinkFrom(SECRET), 'AbCdEfGhIjKlMnOpQrStUvWx');
    assert.throws(
        () => signInLinkFrom('Your code is 1234 5678.'),
        (error: Error) => !error.message.includes('1234')
    );
});

test('mailboxOn and mailboxOff post the switch and say when the org has no mailbox', async () => {
    const { api, calls } = fakeApi([{ status: 200 }, { status: 200 }, { status: 404 }]);
    assert.equal(await mailboxOn(api), true);
    assert.equal(await mailboxOff(api), true);
    assert.equal(await mailboxOn(api), false);
    assert.deepEqual(
        calls.map((call) => [call.method, call.url, call.options]),
        [
            ['post', MAILBOX_PATH, { data: { on: true } }],
            ['post', MAILBOX_PATH, { data: { on: false } }],
            ['post', MAILBOX_PATH, { data: { on: true } }]
        ]
    );
});
