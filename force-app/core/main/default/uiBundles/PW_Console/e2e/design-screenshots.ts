// Opens Portwood Console from the App Launcher in a scratch org and takes a
// picture of each step of the demo wizard, for docs/build/screenshots/design.
//
//   npm run screenshots:design -- --org <alias>
//   PW_BROWSER_CHANNEL=chrome npm run screenshots:design -- --org <alias>   (use installed Chrome)
//
// The login URL comes from the Salesforce CLI at run time. It is never
// written down or printed, and the pictures show only the Console itself,
// not the platform's "Logged in as" line.
import { execFile } from 'node:child_process';
import { mkdirSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { promisify } from 'node:util';
import { chromium, type Page } from '@playwright/test';

const run = promisify(execFile);
const ALIAS = /^[A-Za-z0-9._@-]+$/;
const BUNDLE = resolve(import.meta.dirname, '..');
const OUT = resolve(BUNDLE, '../../../../../../docs/build/screenshots/design');
const CONSOLE_PATH = '/app/c__PW_Console';

function orgAlias(argv: string[]): string {
  const index = argv.indexOf('--org');
  const alias =
    index >= 0 ? (argv[index + 1] ?? '') : (process.env.PW_ORG_ALIAS ?? '');
  if (!ALIAS.test(alias))
    throw new Error(
      'Name the scratch org: npm run screenshots:design -- --org <alias>'
    );
  return alias;
}

async function loginUrl(alias: string): Promise<string> {
  const { stdout } = await run(
    'sf',
    [
      'org',
      'open',
      '--url-only',
      '--json',
      '--target-org',
      alias,
      '--path',
      '/lightning/page/home',
    ],
    {
      env: {
        ...process.env,
        FORCE_COLOR: '0',
        NO_COLOR: '1',
        SF_DISABLE_TELEMETRY: 'true',
      },
      maxBuffer: 1024 * 1024,
    }
  );
  const parsed = JSON.parse(stdout.slice(stdout.indexOf('{'))) as {
    result?: { url?: string };
  };
  const url = parsed.result?.url;
  if (!url?.startsWith('https://'))
    throw new Error(`The Salesforce CLI gave no login URL for org "${alias}".`);
  return url;
}

/**
 * A picture of the whole Console page. The platform's "Logged in as" line is
 * hidden while the picture is taken, so no username is ever in a picture.
 */
async function shoot(page: Page, name: string): Promise<void> {
  await page.waitForTimeout(300);
  await page.screenshot({
    path: join(OUT, `${name}.png`),
    fullPage: true,
    animations: 'disabled',
    style: 'sf-session-banner { display: none !important; }',
  });
  process.stdout.write(`  ${name}.png\n`);
}

async function stepReady(page: Page, stepId: string): Promise<void> {
  await page
    .locator(`form[data-pw-wizard-step="${stepId}"][data-pw-state="ready"]`)
    .waitFor({ timeout: 30_000 });
}

async function next(page: Page): Promise<void> {
  await page.getByRole('button', { name: 'Next', exact: true }).click();
}

async function main(): Promise<void> {
  const alias = orgAlias(process.argv.slice(2));
  mkdirSync(OUT, { recursive: true });
  const browser = await chromium.launch({
    channel: process.env.PW_BROWSER_CHANNEL || undefined,
    headless: true,
  });
  try {
    const context = await browser.newContext({
      viewport: { width: 1280, height: 800 },
      locale: 'en-US',
      timezoneId: 'America/Chicago',
      colorScheme: 'light',
    });
    const lightning = await context.newPage();
    await lightning.goto(await loginUrl(alias), {
      waitUntil: 'domcontentloaded',
    });
    await lightning.waitForURL(/\/lightning\//, { timeout: 90_000 });
    const org = new URL(lightning.url()).origin;

    process.stdout.write('Opening Portwood Console from the App Launcher\n');
    await lightning.getByRole('button', { name: 'App Launcher' }).click();
    await lightning
      .getByPlaceholder('Search apps and items...')
      .fill('Portwood Console');
    const item = lightning
      .getByRole('option', { name: /Portwood Console/ })
      .first();
    await item.waitFor();
    const [page] = await Promise.all([
      context.waitForEvent('page'),
      item.click(),
    ]);
    await page.waitForLoadState('domcontentloaded');
    const appUrl = new URL(page.url());
    if (appUrl.pathname !== CONSOLE_PATH)
      throw new Error(
        `The App Launcher opened ${appUrl.pathname}, not ${CONSOLE_PATH}.`
      );

    await page
      .getByRole('heading', { level: 1, name: 'Home' })
      .waitFor({ timeout: 60_000 });
    await shoot(page, '01-home');

    await page.getByRole('link', { name: 'New shift schedule' }).click();
    const steps: [string, string][] = [
      ['program', '02-step-program'],
      ['role', '03-step-role'],
      ['repeat', '04-step-repeat'],
      ['when-weekly', '05-step-when'],
      ['weeks', '06-step-weeks'],
      ['people', '07-step-people'],
      ['where', '08-step-where'],
      ['skip', '09-step-holidays'],
    ];
    for (const [stepId, name] of steps) {
      await stepReady(page, stepId);
      await shoot(page, name);
      if (stepId === 'when-weekly') {
        // Show how a problem looks on a step, then fix it.
        const end = page.getByLabel('Ends at');
        await end.fill('08:00');
        await next(page);
        await page
          .getByRole('alert')
          .getByText('Please fix 1 thing on this step.')
          .waitFor();
        await shoot(page, '05b-step-when-problem');
        await end.fill('12:00');
      }
      if (stepId === 'program') {
        await page.getByRole('button', { name: 'How to do this step' }).click();
        await page.getByRole('complementary', { name: 'Help' }).waitFor();
        await shoot(page, '02b-help-panel');
        await page.getByRole('button', { name: 'Close help' }).click();
      }
      await next(page);
    }
    await stepReady(page, 'custom-fields');
    await page.getByRole('textbox', { name: 'Grant number' }).fill('G-1042');
    await shoot(page, '10-step-more-details');
    await next(page);
    await stepReady(page, 'review');
    await shoot(page, '11-review');
    await page.getByRole('button', { name: 'Publish', exact: true }).click();
    await page.locator('[data-pw-wizard-done]').waitFor();
    await shoot(page, '12-done');

    // Stop saves a draft and goes Home, where "Finish it" picks it up.
    await page.getByRole('link', { name: 'Go to Home' }).click();
    await page.getByRole('link', { name: 'New shift schedule' }).click();
    await stepReady(page, 'program');
    await next(page);
    await stepReady(page, 'role');
    await page.getByRole('button', { name: 'Stop', exact: true }).click();
    await page.getByText('Food Pantry, saved at step 2').waitFor();
    await shoot(page, '13-stopped-draft-on-home');

    // A deep link from the org's Lightning host lands on the same route.
    await lightning.goto(`${org}${CONSOLE_PATH}#/demo/new-shift-schedule`, {
      waitUntil: 'domcontentloaded',
    });
    await lightning
      .getByRole('heading', { level: 2, name: 'Which program is this for?' })
      .waitFor({ timeout: 60_000 });
    const landed = new URL(lightning.url());
    process.stdout.write(
      `Deep link landed on ${landed.pathname}${landed.hash}\n`
    );
  } finally {
    await browser.close();
  }
}

main().catch((error: unknown) => {
  process.stderr.write(
    `${error instanceof Error ? error.message : String(error)}\n`
  );
  process.exitCode = 1;
});
