import { resolve } from 'node:path';
import type { Plugin } from 'vite';
import { defineConfig } from 'vitest/config';
import react from '@vitejs/plugin-react';
import salesforce from '@salesforce/vite-plugin-ui-bundle';
// Shared with PW_Console: maps the shipped message catalog back to its JSON source.
import { jsonWithSourcemap } from '../../../../../../tools/vite/json-sourcemap.ts';

const SRC = resolve(__dirname, 'src');

/**
 * The Console's UI kit (src/ui), wizard engine (src/wizard), and i18n runtime
 * (src/i18n), linked in as node_modules/@portwood/kit by scripts/link-kit.ts,
 * so one kit serves both apps with no copy (decision D1). The links are kept
 * as links (preserveSymlinks below), so the sourcemap names the kit as a
 * package. docs/build/portal-kit.md says why, and how the scan still checks it.
 */
const KIT = resolve(__dirname, 'node_modules/@portwood/kit');

/**
 * Packages the kit imports. Each resolves from this bundle's node_modules, so
 * the kit and the portal share one copy (one React, one router context).
 */
const SHARED_PACKAGES = [
  'react',
  'react-dom',
  'react-router',
  'radix-ui',
  'lucide-react',
  'axe-core',
  '@testing-library/react',
  '@testing-library/user-event',
];

/**
 * The i18n runtime reads its message catalog from ./generated/catalog beside
 * it. In the portal that is the portal's own generated catalog.
 */
function portalCatalog(): Plugin {
  const translator = resolve(KIT, 'i18n/translator.ts');
  const catalog = resolve(SRC, 'i18n/generated/catalog.ts');
  return {
    name: 'pw-portal-catalog',
    enforce: 'pre',
    resolveId(source, importer) {
      const from = importer?.split('?')[0];
      return source === './generated/catalog' && from === translator
        ? catalog
        : null;
    },
  };
}

/**
 * Adds the app's entry script while Vite reads index.html, so the source page
 * has no script tag of its own (the built page in dist/ gets the bundled one).
 */
function portalEntry(): Plugin {
  return {
    name: 'pw-portal-entry',
    transformIndexHtml: {
      order: 'pre',
      handler: () => [
        {
          tag: 'script',
          attrs: { type: 'module', src: '/src/main.tsx' },
          injectTo: 'body',
        },
      ],
    },
  };
}

export default defineConfig({
  base: './',
  plugins: [
    jsonWithSourcemap(SRC),
    portalCatalog(),
    portalEntry(),
    react(),
    salesforce(),
  ],

  build: {
    outDir: resolve(__dirname, 'dist'),
    assetsDir: 'assets',
    // Code Analyzer's uibundle engine checks every shipped file against its sourcemap.
    sourcemap: true,
  },

  resolve: {
    dedupe: SHARED_PACKAGES,
    preserveSymlinks: true,
    alias: [
      { find: /^@\/ui(?=\/|$)/, replacement: resolve(KIT, 'ui') },
      { find: /^@\/wizard(?=\/|$)/, replacement: resolve(KIT, 'wizard') },
      { find: /^@\/i18n$/, replacement: resolve(KIT, 'i18n/index.ts') },
      { find: /^@\//, replacement: `${SRC}/` },
    ],
  },

  test: {
    root: resolve(__dirname),
    environment: 'jsdom',
    setupFiles: ['./src/test/setup.ts'],
    include: ['src/**/*.test.{ts,tsx}'],
    css: false,
    testTimeout: 15000,
    server: { deps: { inline: [/node_modules\/@portwood\/kit\//] } },
    coverage: {
      provider: 'v8',
      reporter: ['text-summary', 'text'],
      include: ['src/App.tsx'],
      thresholds: { lines: 90, statements: 90, functions: 85, branches: 85 },
    },
  },
});
