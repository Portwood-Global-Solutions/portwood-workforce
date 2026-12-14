import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { cleanup, screen, waitFor } from '@testing-library/react';
import { afterEach, describe, expect, it } from 'vitest';
import { renderRoutes } from '@/test/render';
import { expectNoAxeViolations } from '@/test/axe';
import { discoverScreenRoutes } from '@/console/navigation';
import { CONSOLE_HELP } from '@/console/ConsoleLayout';
import { helpIndex } from '@/console/generated/helpIndex';
import { en, es } from '@/i18n/generated/catalog';
import { demoScreenRoute, routes } from './routes';

/**
 * The design standard's checks that a test can make (docs/design/standard.md,
 * "Definition of done"). Every Console route opens on the mock data and must
 * have one page title, at most one blue button, no axe problems, and a help
 * article that exists. Overflow at 1400 and 390 needs a real browser:
 * e2e/layout-check.ts runs that against the dev server.
 */

const SAMPLE_PARAMS: Record<string, string> = {
  contactId: '003PW0002665644819',
};

const screens = [...discoverScreenRoutes(), demoScreenRoute];
const paths = [
  '/',
  ...screens.map(
    s =>
      `/${s.path.replace(/:(\w+)/g, (_, name: string) => SAMPLE_PARAMS[name] ?? name)}`
  ),
  '/no-such-page',
];

afterEach(() => cleanup());

/** Waits until nothing on the page says it is loading. */
async function settled() {
  await screen.findByRole('heading', { level: 1 });
  await waitFor(
    () => {
      const main = screen.getByRole('main');
      expect(main.querySelector('[aria-busy="true"]')).toBeNull();
      expect(main.querySelector('.pw-icon--spin')).toBeNull();
    },
    { timeout: 3000 }
  );
}

describe('design rules on every Console route', () => {
  it.each(paths)(
    '%s has one title, at most one blue button, and no axe problems',
    async path => {
      renderRoutes(routes, { route: path });
      await settled();
      const main = screen.getByRole('main');
      expect(main.querySelectorAll('h1')).toHaveLength(1);
      const blue = [...main.querySelectorAll('[data-pw-action="go"]')].filter(
        button => !button.closest('dialog, [role="dialog"]')
      );
      expect(
        blue.map(button => button.textContent),
        'One blue button per view: make the others plain'
      ).toHaveLength(Math.min(blue.length, 1));
      await expectNoAxeViolations();
    },
    15000
  );
});

describe('help on every Console route', () => {
  it('names an article that ships in PW_Help for every screen route', () => {
    const missing = screens
      .filter(s => !s.help || !(s.help in helpIndex.articles))
      .map(s => `${s.path}: ${s.help ?? 'no help'}`);
    expect(missing).toEqual([]);
    expect(CONSOLE_HELP in helpIndex.articles).toBe(true);
  });

  it('ships every article a page or wizard step names, with enough steps', () => {
    const src = join(process.cwd(), 'src');
    const files: string[] = [];
    const walk = (dir: string) => {
      for (const entry of readdirSync(dir, { withFileTypes: true })) {
        const path = join(dir, entry.name);
        if (entry.isDirectory()) walk(path);
        else if (/\.tsx?$/.test(entry.name) && !/\.test\./.test(entry.name))
          files.push(path);
      }
    };
    walk(src);
    const problems: string[] = [];
    for (const file of files) {
      const text = readFileSync(file, 'utf8');
      const slugs = [
        ...text.matchAll(/HELP(?:_SLUG)?\s*=\s*'([a-z0-9-]+)'/g),
        ...text.matchAll(/usePageHelp\('([a-z0-9-]+)'/g),
      ].map(m => m[1] as string);
      const steps = [...text.matchAll(/helpStep:\s*(\d+)/g)].map(m =>
        Number(m[1])
      );
      for (const slug of slugs) {
        const article = helpIndex.articles[slug];
        if (!article) {
          problems.push(`${file}: no article "${slug}"`);
          continue;
        }
        const most = Math.max(0, ...steps);
        if (article.steps.length < most) {
          problems.push(
            `${file}: "${slug}" has ${article.steps.length} steps; a wizard step points at step ${most}`
          );
        }
      }
    }
    expect(problems).toEqual([]);
  });
});

describe('labels leave "(optional)" to the kit', () => {
  // Field adds common.field.optional after the label of every field that is
  // not required, so a label that says it too reads "(optional) (optional)".
  const OWN_KEY = 'common.field.optional';
  const words = [en[OWN_KEY], es[OWN_KEY]].filter((word): word is string =>
    Boolean(word)
  );

  it.each([
    ['en', en],
    ['es', es],
  ] as const)("no %s label but the kit's own says it", (_, catalog) => {
    const saying = Object.entries(catalog)
      .filter(([key]) => key !== OWN_KEY)
      .filter(([, text]) =>
        words.some(word =>
          (text ?? '').toLowerCase().includes(word.toLowerCase())
        )
      )
      .map(([key]) => key);
    expect(saying).toEqual([]);
  });
});
