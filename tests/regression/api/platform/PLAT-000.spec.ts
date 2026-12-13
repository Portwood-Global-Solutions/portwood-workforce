// Regression script for PLAT-000 (API): portal REST calls answer in plain JSON.
// Scenarios: score/acceptance/platform.feature. Movement 0 example for the regression harness: every
// service card's API script follows this pattern (tests/regression/README.md).

import type { APIResponse } from '@playwright/test';
import { apexRest, expect, test } from '../../lib/fixtures.ts';
import { errorLabel } from '../../lib/labels.ts';

/** A value shaped like a real portal session (43 base64url characters) that no session matches. */
const FORGED_SESSION = 'A'.repeat(21) + '_' + 'b'.repeat(21);

/** Checks a Portwood error answer: the status, a JSON body of exactly labelKey and message, no HTML. */
async function expectLabeledError(response: APIResponse, status: number, labelKey: string): Promise<void> {
    const text = await response.text();
    expect(response.status(), `status for ${labelKey}; the answer was: ${text.slice(0, 300)}`).toBe(status);
    expect(response.headers()['content-type']).toMatch(/^application\/json/);
    expect(text).not.toMatch(/<\s*(!doctype|html|body|head)\b/i);
    expect(text).not.toMatch(/\b(System\.\w+Exception|Class\.PW_\w+|line \d+, column \d+)/);
    const body = JSON.parse(text) as Record<string, unknown>;
    expect(Object.keys(body).sort()).toEqual(['labelKey', 'message']);
    expect(body.labelKey).toBe(labelKey);
    expect(body.message).toBe(errorLabel(labelKey));
}

test.describe('PLAT-000 Portal REST calls answer in plain JSON', () => {
    test('An operation that is not built yet answers with its labeled error @card:PLAT-000', async ({ orgApi }) => {
        // Given a scratch org with both packages deployed, and an admin signed in through the API
        // When the admin posts {} to the public chapters list, whose service is still the generated stub
        const response = await orgApi.request.post(apexRest('chapters/listPublicChapters'), { data: {} });
        // Then the answer is 501 with the not-built-yet label, in JSON, with no HTML and no stack trace
        await expectLabeledError(response, 501, 'PW_Error_Not_Implemented');
        expect(response.headers()['cache-control']).toContain('no-store');
    });

    test('A portal call with no session is refused before the service runs @card:PLAT-000', async ({ orgApi }) => {
        // Given an admin signed in through the API (a Salesforce user, not a portal session)
        // When the admin asks who the portal session belongs to, with no session and then a forged one
        const noSession = await orgApi.request.post(apexRest('portal-identity/whoAmI'), { data: {} });
        const forged = await orgApi.request.post(apexRest('portal-identity/whoAmI'), {
            data: { session: FORGED_SESSION }
        });
        // Then PW_IdentityResolver fails closed: both answer 401 with the not-authorized label
        await expectLabeledError(noSession, 401, 'PW_Error_Not_Authorized');
        await expectLabeledError(forged, 401, 'PW_Error_Not_Authorized');
    });

    test('An unknown operation or a malformed body is refused in plain JSON @card:PLAT-000', async ({ orgApi }) => {
        // Given an admin signed in through the API
        // When the admin posts to an operation the portal-identity resource does not serve
        const unknown = await orgApi.request.post(apexRest('portal-identity/noSuchOperation'), { data: {} });
        // Then the call is refused with PW_Error_Not_Found and status 404
        await expectLabeledError(unknown, 404, 'PW_Error_Not_Found');
        // When the admin posts a body with a field the operation does not take
        const malformed = await orgApi.request.post(apexRest('portal-identity/whoAmI'), {
            data: { session: FORGED_SESSION, contactId: '003000000000000AAA' }
        });
        // Then the call is refused with PW_Error_Validation and status 400
        await expectLabeledError(malformed, 400, 'PW_Error_Validation');
    });

    test('A call with no Salesforce session is refused @card:PLAT-000', async ({ orgApi }) => {
        // Given no Salesforce session at all
        // When anyone posts {} to the public chapters list on the org's API host
        const response = await orgApi.anonymous.post(apexRest('chapters/listPublicChapters'), { data: {} });
        // Then the platform refuses it with 401 and INVALID_SESSION_ID, in JSON, before any Portwood code runs
        expect(response.status()).toBe(401);
        expect(response.headers()['content-type']).toMatch(/^application\/json/);
        const text = await response.text();
        expect(text).not.toMatch(/<\s*(!doctype|html|body|head)\b/i);
        const body = JSON.parse(text) as Array<{ errorCode?: string }>;
        expect(body.map((error) => error.errorCode)).toContain('INVALID_SESSION_ID');
        expect(text).not.toContain('labelKey');
    });
});
