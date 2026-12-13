/**
 * Movement 0 React guest spike: small org mode (guest, no login).
 * See docs/decisions/0001-portal-framework.md for what each check proves.
 */
import { writeFileSync } from 'node:fs';
import { expect, test, type APIRequestContext, type Page } from '@playwright/test';
import { API_VERSION, apiBase, evidence, optional, required, siteOrigin, siteUrl } from './env.ts';

const PUBLISHED = ['Beach cleanup', 'Food bank sort'];
const HIDDEN = ['Draft gala setup', 'STAFF ONLY'];
const OUTSIDE_ORIGIN = 'https://outside.example.test';

/** Removes record Ids, org Ids, and the org's My Domain name so evidence files can be committed. */
function redact(text: string): string {
  const myDomain = new URL(siteUrl()).hostname.split('.')[0];
  return text
    .split(myDomain)
    .join('<my-domain>')
    .replace(/\b(?=[A-Za-z0-9]*\d)[0a][A-Za-z0-9]{14}(?:[A-Za-z0-9]{3})?\b/g, '<id>');
}

function leaks(body: string): boolean {
  return [...PUBLISHED, ...HIDDEN, 'PW_Internal_Note__c":"'].some((needle) => body.includes(needle));
}

async function openAsGuest(page: Page): Promise<void> {
  await page.goto(`${siteUrl()}/`);
  await expect(page.getByTestId('pw-opps')).toBeVisible();
}

test('guest: the React page loads, calls guest Apex, and shows only published, allow-listed data', async ({ page }) => {
  const apiCalls: string[] = [];
  page.on('response', (response) => {
    if (response.url().includes('/sf/api/')) {
      apiCalls.push(`${response.request().method()} ${new URL(response.url()).pathname} -> ${response.status()}`);
    }
  });

  await openAsGuest(page);

  await expect(page.getByTestId('pw-opp')).toHaveCount(PUBLISHED.length);
  for (const title of PUBLISHED) {
    await expect(page.getByTestId('pw-opps')).toContainText(title);
  }
  const html = await page.content();
  for (const hidden of HIDDEN) {
    expect(html).not.toContain(hidden);
  }
  await expect(page.getByTestId('pw-identity')).toHaveAttribute('data-mode', 'none');
  expect(apiCalls.some((call) => call.includes('/services/apexrest/pw/spike/opportunities -> 200'))).toBe(true);

  await page.screenshot({ path: evidence('guest-home.png'), fullPage: true });
  writeFileSync(evidence('guest-api-calls.txt'), `${apiCalls.map(redact).join('\n')}\n`);
});

test('guest: a magic link session key resolves to its Contact, and the key leaves the address bar', async ({ page }) => {
  await page.goto(`${siteUrl()}/#token=${required('PW_SPIKE_TOKEN')}`);
  const identity = page.getByTestId('pw-identity');
  await expect(identity).toHaveAttribute('data-mode', 'small');
  await expect(identity).toHaveAttribute('data-contact-id', /^003[A-Za-z0-9]{12,15}$/);
  expect(page.url()).not.toContain('token');
  await page.screenshot({
    path: evidence('guest-magic-link.png'),
    fullPage: true,
    mask: [identity.locator('code')],
  });
});

test('guest: unknown, malformed, and blank keys fail closed with the same answer', async ({ request }) => {
  const bodies: string[] = [];
  for (const token of ['A'.repeat(43), 'not a key!', 'x'.repeat(500), '']) {
    const response = await request.post(`${apiBase()}/services/apexrest/pw/spike/whoami`, {
      data: { token },
    });
    expect(response.status()).toBe(401);
    bodies.push(await response.text());
  }
  expect(new Set(bodies).size).toBe(1);
  expect(JSON.parse(bodies[0])).toEqual({ signedIn: false, mode: 'none', firstName: null, contactId: null });
});

test('guest: no API path reads the spike object directly', async ({ page }) => {
  await openAsGuest(page);
  const recordId = required('PW_SPIKE_RECORD_ID');
  const soql = encodeURIComponent('SELECT Id, Name, PW_Internal_Note__c FROM PW_Spike_Opportunity__c');
  const graphql = {
    query:
      'query { uiapi { query { PW_Spike_Opportunity__c { edges { node { Id Name { value } PW_Internal_Note__c { value } } } } } } }',
  };
  const auraMessage = JSON.stringify({
    actions: [
      {
        id: '1;a',
        descriptor: 'aura://RecordUiController/ACTION$getRecordWithFields',
        callingDescriptor: 'UNKNOWN',
        params: { recordId, fields: ['PW_Spike_Opportunity__c.Name', 'PW_Spike_Opportunity__c.PW_Internal_Note__c'] },
      },
    ],
  });
  const auraForm = {
    message: auraMessage,
    'aura.context': JSON.stringify({ mode: 'PROD', app: 'siteforce:communityApp', fwuid: '', loaded: {} }),
    'aura.token': 'null',
  };

  const probes: Array<{ name: string; run: (api: APIRequestContext) => Promise<{ status: number; body: string }> }> = [
    { name: 'REST sobjects via site API proxy', run: get(`${apiBase()}/services/data/${API_VERSION}/sobjects/PW_Spike_Opportunity__c/${recordId}`) },
    { name: 'REST query via site API proxy', run: get(`${apiBase()}/services/data/${API_VERSION}/query?q=${soql}`) },
    { name: 'UI API record via site API proxy', run: get(`${apiBase()}/services/data/${API_VERSION}/ui-api/records/${recordId}?fields=PW_Spike_Opportunity__c.Name`) },
    { name: 'GraphQL via site API proxy', run: post(`${apiBase()}/services/data/${API_VERSION}/graphql`, graphql) },
    { name: 'REST sobjects on site path', run: get(`${siteUrl()}/services/data/${API_VERSION}/sobjects/PW_Spike_Opportunity__c/${recordId}`) },
    { name: 'REST query on site path', run: get(`${siteUrl()}/services/data/${API_VERSION}/query?q=${soql}`) },
    { name: 'REST query on vforcesite path', run: get(`${siteOrigin()}/volunteervforcesite/services/data/${API_VERSION}/query?q=${soql}`) },
    { name: 'GraphQL on site path', run: post(`${siteUrl()}/services/data/${API_VERSION}/graphql`, graphql) },
    { name: 'Aura getRecord on site path', run: form(`${siteUrl()}/s/sfsites/aura?r=1`, auraForm) },
    { name: 'Aura getRecord on vforcesite path', run: form(`${siteOrigin()}/volunteervforcesite/s/sfsites/aura?r=1`, auraForm) },
  ];

  const results: string[] = [];
  for (const probe of probes) {
    const { status, body } = await probe.run(page.request);
    results.push(`${probe.name}: HTTP ${status} ${redact(body.replace(/\s+/g, ' ').slice(0, 160))}`);
    expect.soft(leaks(body), `${probe.name} returned record data`).toBe(false);
  }
  writeFileSync(evidence('guest-api-denials.txt'), `${results.join('\n')}\n`);
});

test('link previews: each page type serves its own title and image to a crawler (no JavaScript)', async ({ request }) => {
  const read = async (path: string) => {
    const html = await (await request.get(`${siteUrl()}${path}`)).text();
    const meta = (property: string) =>
      html.match(new RegExp(`<meta property="${property}" content="([^"]*)"`))?.[1] ?? '';
    return { title: html.match(/<title>([^<]*)<\/title>/)?.[1] ?? '', ogTitle: meta('og:title'), ogImage: meta('og:image') };
  };
  const home = await read('/');
  const first = await read('/opportunity/beach-cleanup');
  const second = await read('/opportunity/food-bank-sort');
  writeFileSync(evidence('link-preview-tags.json'), `${JSON.stringify({ home, first, second }, null, 2)}\n`);

  expect(home.ogTitle).toBe('Volunteer with us');
  expect(first.ogTitle).toBe('Volunteer opportunity');
  expect(first.ogImage).not.toBe(home.ogImage);
  // Static HTML: two different records get the same tags; per-record tags need server rendering.
  expect(second).toEqual(first);
});

test('framing: an outside origin tries to frame the portal page', async ({ page }) => {
  const refused: string[] = [];
  page.on('console', (message) => {
    if (/Refused to frame|frame-ancestors/i.test(message.text())) {
      refused.push(message.text());
    }
  });
  await page.route(`${OUTSIDE_ORIGIN}/**`, (route) =>
    route.fulfill({
      contentType: 'text/html',
      body: `<!doctype html><title>Outside site</title><h1>Outside site</h1>
        <iframe id="portal" title="Volunteer portal" src="${siteUrl()}/" width="900" height="600"></iframe>`,
    }),
  );
  await page.goto(`${OUTSIDE_ORIGIN}/embed.html`);
  await page.waitForTimeout(8000);

  const frame = page.frames().find((candidate) => candidate.url().startsWith(siteOrigin()));
  const rendered = frame ? await frame.getByTestId('pw-opps').isVisible().catch(() => false) : false;
  const headers = (await page.request.get(`${siteUrl()}/`)).headers();
  const csp = headers['content-security-policy'] ?? '';
  const frameAncestors = csp.match(/frame-ancestors [^;]*/)?.[0] ?? '(none)';
  const outcome = rendered ? 'allowed' : 'blocked';
  writeFileSync(
    evidence(`framing-${outcome}.txt`),
    redact(
      `${frameAncestors}\nx-frame-options: ${headers['x-frame-options'] ?? '(none)'}\nrendered in outside frame: ${rendered}\n${refused.join('\n')}\n`,
    ),
  );
  await page.screenshot({ path: evidence(`framing-${outcome}.png`), fullPage: true });
  expect(outcome).toBe(optional('PW_SPIKE_EXPECT_FRAMING') ?? 'blocked');
});

test('CORS: a script on an outside origin calls the public guest endpoint', async ({ page }) => {
  await page.route(`${OUTSIDE_ORIGIN}/**`, (route) =>
    route.fulfill({ contentType: 'text/html', body: '<!doctype html><title>Outside site</title>' }),
  );
  await page.goto(`${OUTSIDE_ORIGIN}/widget.html`);
  const result = await page.evaluate(async (url) => {
    try {
      const response = await fetch(url, { headers: { Accept: 'application/json' } });
      return `HTTP ${response.status} ${(await response.text()).slice(0, 120)}`;
    } catch (error) {
      return `blocked: ${String(error)}`;
    }
  }, `${apiBase()}/services/apexrest/pw/spike/opportunities`);
  const preflight = await page.request.fetch(`${apiBase()}/services/apexrest/pw/spike/opportunities`, {
    method: 'OPTIONS',
    headers: { Origin: OUTSIDE_ORIGIN, 'Access-Control-Request-Method': 'GET' },
  });
  const allowOrigin = preflight.headers()['access-control-allow-origin'] ?? '(none)';
  const allowHeaders = preflight.headers()['access-control-allow-headers'] ?? '(none)';
  const outcome = result.startsWith('blocked') ? 'blocked' : 'allowed';
  writeFileSync(
    evidence(`cors-${outcome}.txt`),
    redact(
      `cross-origin fetch from ${OUTSIDE_ORIGIN}: ${result}\npreflight HTTP ${preflight.status()} access-control-allow-origin: ${allowOrigin} access-control-allow-headers: ${allowHeaders}\n`,
    ),
  );
  expect(outcome).toBe(optional('PW_SPIKE_EXPECT_CORS') ?? 'blocked');
});

test('performance: bundle size and first load on a cold guest page', async ({ browser }) => {
  const context = await browser.newContext();
  const page = await context.newPage();
  const started = Date.now();
  await page.goto(`${siteUrl()}/`);
  await expect(page.getByTestId('pw-opps')).toBeVisible();
  const wall = Date.now() - started;
  const timing = await page.evaluate(() => {
    const nav = performance.getEntriesByType('navigation')[0] as PerformanceNavigationTiming;
    const ready = performance.getEntriesByName('pw-opportunities-ready')[0];
    const resources = performance.getEntriesByType('resource') as PerformanceResourceTiming[];
    return {
      ttfbMs: Math.round(nav.responseStart - nav.startTime),
      domContentLoadedMs: Math.round(nav.domContentLoadedEventEnd - nav.startTime),
      loadMs: Math.round(nav.loadEventEnd - nav.startTime),
      dataReadyMs: ready ? Math.round(ready.startTime) : null,
      resources: resources.map((entry) => ({
        path: new URL(entry.name).pathname.replace(/\/[0-9a-f]{32}\//, '/<hash>/'),
        transferBytes: entry.transferSize,
        bodyBytes: entry.decodedBodySize,
        ms: Math.round(entry.duration),
      })),
    };
  });
  writeFileSync(evidence('guest-first-load.json'), `${JSON.stringify({ wallClockMs: wall, ...timing }, null, 2)}\n`);
  await context.close();
  expect(timing.dataReadyMs).not.toBeNull();
});

function get(url: string) {
  return async (api: APIRequestContext) => {
    const response = await api.get(url, { headers: { Accept: 'application/json' } });
    return { status: response.status(), body: await response.text() };
  };
}

function post(url: string, data: unknown) {
  return async (api: APIRequestContext) => {
    const response = await api.post(url, { data, headers: { Accept: 'application/json' } });
    return { status: response.status(), body: await response.text() };
  };
}

function form(url: string, fields: Record<string, string>) {
  return async (api: APIRequestContext) => {
    const response = await api.post(url, { form: fields });
    return { status: response.status(), body: await response.text() };
  };
}
