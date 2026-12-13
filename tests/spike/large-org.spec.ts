/**
 * Movement 0 React guest spike: large org mode (an Experience Cloud portal user logs in
 * through the site, and the React app sees that user's Contact).
 */
import { writeFileSync } from 'node:fs';
import { expect, test } from '@playwright/test';
import { API_VERSION, apiBase, evidence, required, siteUrl } from './env.ts';

function redact(text: string): string {
  const myDomain = new URL(siteUrl()).hostname.split('.')[0];
  return text
    .split(myDomain)
    .join('<my-domain>')
    .replace(/\b(?=[A-Za-z0-9]*\d)[0a][A-Za-z0-9]{14}(?:[A-Za-z0-9]{3})?\b/g, '<id>');
}

test('large org mode: a portal user logs in through the site and the React app sees their ContactId', async ({ page }) => {
  const apiCalls: string[] = [];
  page.on('response', (response) => {
    if (response.url().includes('/sf/api/')) {
      apiCalls.push(`${response.request().method()} ${new URL(response.url()).pathname} -> ${response.status()}`);
    }
  });

  await page.goto(`${siteUrl()}/`);
  await expect(page.getByTestId('pw-identity')).toHaveAttribute('data-mode', 'none');
  await page.getByLabel('Username').fill(required('PW_SPIKE_PORTAL_USERNAME'));
  await page.getByLabel('Password').fill(required('PW_SPIKE_PORTAL_PASSWORD'));
  await page.getByRole('button', { name: 'Sign in' }).click();

  const identity = page.getByTestId('pw-identity');
  await expect(identity).toHaveAttribute('data-mode', 'large', { timeout: 30_000 });
  await expect(identity).toHaveAttribute('data-contact-id', required('PW_SPIKE_PORTAL_CONTACT_ID'));
  await expect(page.getByTestId('pw-opp')).toHaveCount(2);
  await page.screenshot({ path: evidence('large-org-signed-in.png'), fullPage: true, mask: [identity.locator('code')] });

  // What the platform does for a logged-in site session.
  const csrf = await page.request.get(`${apiBase()}/services/data/${API_VERSION}/ui-api/session/csrf`);
  const csrfToken = ((await csrf.json()) as { csrfToken?: string }).csrfToken ?? '';
  const whoami = `${apiBase()}/services/apexrest/pw/spike/whoami`;
  const withCsrf = await page.request.post(whoami, { data: { token: '' }, headers: { 'X-CSRF-Token': csrfToken } });
  const noCsrfPost = await page.request.post(whoami, { data: { token: '' } });
  expect(withCsrf.status()).toBe(200);
  expect(noCsrfPost.status()).toBe(401);
  const directRead = await page.request.post(`${apiBase()}/services/data/${API_VERSION}/graphql`, {
    data: { query: 'query { uiapi { query { PW_Spike_Opportunity__c { edges { node { Name { value } } } } } } }' },
    headers: { 'X-CSRF-Token': csrfToken },
  });
  const directBody = await directRead.text();
  expect(directBody).not.toContain('Beach cleanup');

  writeFileSync(
    evidence('large-org.txt'),
    redact(
      [
        ...apiCalls,
        `CSRF token endpoint for the logged-in user: HTTP ${csrf.status()}`,
        `Apex REST POST with X-CSRF-Token for the logged-in user: HTTP ${withCsrf.status()} ${(await withCsrf.text()).slice(0, 120)}`,
        `Apex REST POST without X-CSRF-Token for the logged-in user: HTTP ${noCsrfPost.status()} ${(await noCsrfPost.text()).trim().slice(0, 120)}`,
        `GraphQL read of the spike object as the portal user: HTTP ${directRead.status()} ${directBody.replace(/\s+/g, ' ').slice(0, 160)}`,
      ].join('\n') + '\n',
    ),
  );
});
