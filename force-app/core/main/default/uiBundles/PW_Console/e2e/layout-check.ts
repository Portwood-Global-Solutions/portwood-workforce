/**
 * The design standard's browser checks (docs/design/standard.md, "Definition
 * of done"), run against the Console on its mock data:
 *
 *   - nothing scrolls sideways at 1400 and at 390 pixels wide;
 *   - at most one blue button on the page (dialogs aside);
 *   - axe finds no WCAG 2.1 AA problems.
 *
 * Start the dev server first (npm run dev), then:
 *   npm run check:layout
 *   npm run check:layout -- http://localhost:5301
 *
 * Every route the Console discovers is checked. Nothing leaves this machine:
 * axe is loaded from this bundle's node_modules.
 */
import { readdirSync, readFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { createRequire } from 'node:module';
import { chromium, type Page } from '@playwright/test';

const BUNDLE = resolve(import.meta.dirname, '..');
const BASE = (process.argv[2] ?? 'http://localhost:5173').replace(/\/$/, '');
const WIDTHS = [1400, 390];
const SAMPLE_PARAMS: Record<string, string> = {
  contactId: '003PW0002665644819',
};

/** Every route path from src/screens/<name>/route.tsx, plus Home. */
function routePaths(): string[] {
  const screens = join(BUNDLE, 'src', 'screens');
  const paths = new Set<string>(['/']);
  for (const entry of readdirSync(screens, { withFileTypes: true })) {
    if (!entry.isDirectory()) continue;
    let text = '';
    try {
      text = readFileSync(join(screens, entry.name, 'route.tsx'), 'utf8');
    } catch {
      continue;
    }
    for (const match of text.matchAll(/path:\s*'([^']+)'/g)) {
      const path = (match[1] as string).replace(
        /:(\w+)/g,
        (_, name: string) => SAMPLE_PARAMS[name] ?? name
      );
      paths.add(`/${path}`);
    }
  }
  return [...paths].sort();
}

interface AxeResult {
  violations: { id: string; impact: string | null; nodes: unknown[] }[];
}

async function check(page: Page, path: string, width: number) {
  const problems: string[] = [];
  await page.setViewportSize({ width, height: 900 });
  await page.goto(`${BASE}/#${path}`, { waitUntil: 'networkidle' });
  await page.locator('h1').first().waitFor({ timeout: 15_000 });
  await page.waitForTimeout(400);

  const overflow = await page.evaluate(() => {
    const root = document.documentElement;
    return root.scrollWidth - root.clientWidth;
  });
  if (overflow > 0)
    problems.push(`scrolls sideways by ${overflow}px at ${width}`);

  const blue = await page
    .locator('main [data-pw-action="go"]:visible')
    .evaluateAll(
      buttons =>
        buttons.filter(button => !button.closest('dialog, [role="dialog"]'))
          .length
    );
  if (blue > 1) problems.push(`${blue} blue buttons at ${width}`);

  if (width === WIDTHS[0]) {
    const require = createRequire(join(BUNDLE, 'package.json'));
    await page.addScriptTag({ path: require.resolve('axe-core/axe.min.js') });
    const result = (await page.evaluate(() =>
      (
        window as unknown as {
          axe: { run: (options: object) => Promise<unknown> };
        }
      ).axe.run({
        runOnly: { type: 'tag', values: ['wcag2a', 'wcag2aa', 'wcag21aa'] },
      })
    )) as AxeResult;
    for (const violation of result.violations) {
      problems.push(
        `axe ${violation.id} (${violation.impact ?? 'n/a'}) on ${violation.nodes.length} element(s)`
      );
    }
  }
  return problems;
}

/** Playwright's own Chromium, or the installed Chrome when that is missing. */
async function launch() {
  try {
    return await chromium.launch();
  } catch {
    return chromium.launch({ channel: 'chrome' });
  }
}

async function main() {
  const browser = await launch();
  const page = await browser.newPage({ locale: 'en-US' });
  let failed = 0;
  for (const path of routePaths()) {
    for (const width of WIDTHS) {
      const problems = await check(page, path, width);
      if (problems.length) {
        failed += problems.length;
        for (const problem of problems)
          process.stdout.write(`  ${path}: ${problem}\n`);
      }
    }
  }
  await browser.close();
  if (failed) {
    process.stdout.write(`check:layout found ${failed} problem(s).\n`);
    process.exitCode = 1;
  } else {
    process.stdout.write('check:layout passed.\n');
  }
}

await main();
