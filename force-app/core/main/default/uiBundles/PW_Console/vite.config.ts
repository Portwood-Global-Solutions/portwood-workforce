import { existsSync } from 'node:fs';
import { readFile } from 'node:fs/promises';
import { resolve, sep } from 'node:path';
import type { Plugin } from 'vite';
import { defineConfig } from 'vitest/config';
import react from '@vitejs/plugin-react';
import salesforce from '@salesforce/vite-plugin-ui-bundle';
import codegen from 'vite-plugin-graphql-codegen';

// The org's GraphQL schema lives at the repository root once someone runs
// `npm run graphql:schema`. Without it the build skips codegen.
const schemaPath = resolve(__dirname, '../../../../../../schema.graphql');
const schemaExists = existsSync(schemaPath);

/**
 * Adds the app's entry script while Vite reads index.html, so the source page
 * has no script tag of its own (the built page in dist/ gets the bundled one).
 */
function consoleEntry(): Plugin {
  return {
    name: 'pw-console-entry',
    transformIndexHtml: {
      order: 'pre',
      handler: () => [
        {
          tag: 'script',
          attrs: { type: 'module', src: '/src/app.tsx' },
          injectTo: 'body',
        },
      ],
    },
  };
}

const BASE64 =
  'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';

/** One sourcemap number, as base64 VLQ. */
function vlq(value: number): string {
  let rest = value < 0 ? (-value << 1) | 1 : value << 1;
  let out = '';
  do {
    let digit = rest & 31;
    rest >>>= 5;
    if (rest > 0) digit |= 32;
    out += BASE64[digit];
  } while (rest > 0);
  return out;
}

/** A key the minifier writes without quotes ({"path": 1} becomes {path:1}). */
const BARE_KEY = /^(?:[A-Za-z_$][\w$]*|0|[1-9]\d*)$/;

/**
 * The column where each JSON token on one line starts, and the column it maps
 * to. JSON strings never span lines. A key the minifier unquotes maps to its
 * first letter, so the shipped `path` points at `path`, not at a quote.
 */
function tokenStarts(line: string): [number, number][] {
  const starts: [number, number][] = [];
  let col = 0;
  while (col < line.length) {
    const ch = line[col] ?? '';
    if (/\s/.test(ch)) {
      col += 1;
    } else if (ch === '"') {
      const start = col;
      col += 1;
      while (col < line.length && line[col] !== '"')
        col += line[col] === '\\' ? 2 : 1;
      col += 1;
      const isKey = /^\s*:/.test(line.slice(col));
      const bare = isKey && BARE_KEY.test(line.slice(start + 1, col - 1));
      starts.push([start, bare ? start + 1 : start]);
    } else if ('{}[],:'.includes(ch)) {
      starts.push([col, col]);
      col += 1;
    } else {
      starts.push([col, col]);
      while (col < line.length && !/[\s{}[\],:"]/.test(line[col] ?? ''))
        col += 1;
    }
  }
  return starts;
}

/**
 * Loads the app's own JSON files (the generated message catalog) as a module
 * whose sourcemap points every token back to the JSON file. Vite's JSON plugin
 * emits no sourcemap, and Code Analyzer's uibundle engine reports shipped code
 * that maps to no source.
 */
function jsonWithSourcemap(): Plugin {
  const srcDir = resolve(__dirname, 'src') + sep;
  const suffix = '.pw-json.js';
  return {
    name: 'pw-json-sourcemap',
    apply: 'build',
    enforce: 'pre',
    async resolveId(source, importer, options) {
      if (!source.endsWith('.json') || !importer) return null;
      const resolved = await this.resolve(source, importer, {
        ...options,
        skipSelf: true,
      });
      if (!resolved || resolved.external || !resolved.id.startsWith(srcDir))
        return null;
      return resolved.id + suffix;
    },
    async load(id) {
      if (!id.endsWith(suffix)) return null;
      const file = id.slice(0, -suffix.length);
      const json = await readFile(file, 'utf8');
      JSON.parse(json);
      // Line 1 is the export, so JSON line n is module line n + 1.
      const mapLines = [''];
      let sourceLine = 0;
      let sourceCol = 0;
      json.split('\n').forEach((text, line) => {
        let generatedCol = 0;
        const segments = tokenStarts(text).map(([col, mapsTo]) => {
          const segment =
            vlq(col - generatedCol) +
            vlq(0) +
            vlq(line - sourceLine) +
            vlq(mapsTo - sourceCol);
          generatedCol = col;
          sourceLine = line;
          sourceCol = mapsTo;
          return segment;
        });
        mapLines.push(segments.join(','));
      });
      return {
        code: `export default (\n${json}\n);\n`,
        map: {
          version: 3,
          sources: [file],
          sourcesContent: [json],
          names: [],
          mappings: mapLines.join(';'),
        },
      };
    },
  };
}

export default defineConfig({
  base: './',
  plugins: [
    jsonWithSourcemap(),
    consoleEntry(),
    react(),
    salesforce(),
    ...(schemaExists
      ? [
          codegen({
            configFilePathOverride: resolve(__dirname, 'codegen.yml'),
            runOnStart: true,
            runOnBuild: true,
            enableWatcher: true,
            throwOnBuild: true,
          }),
        ]
      : []),
  ],

  build: {
    outDir: resolve(__dirname, 'dist'),
    assetsDir: 'assets',
    // Code Analyzer's uibundle engine checks every shipped file against its sourcemap.
    sourcemap: true,
  },

  resolve: {
    dedupe: ['react', 'react-dom'],
    alias: {
      '@': resolve(__dirname, './src'),
    },
  },

  test: {
    root: resolve(__dirname),
    environment: 'jsdom',
    setupFiles: ['./src/test/setup.ts'],
    include: ['src/**/*.test.{ts,tsx}'],
    css: false,
    testTimeout: 15000,
    coverage: {
      provider: 'v8',
      reporter: ['text-summary', 'text'],
      include: ['src/{ui,wizard,i18n}/**/*.{ts,tsx}'],
      exclude: ['src/**/*.test.{ts,tsx}', 'src/**/index.ts', 'src/**/*.css'],
      thresholds: {
        branches: 85,
        functions: 85,
        lines: 90,
        statements: 90,
      },
    },
  },
});
