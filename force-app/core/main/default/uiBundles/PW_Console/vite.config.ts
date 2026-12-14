import { existsSync } from 'node:fs';
import { resolve } from 'node:path';
import type { Plugin } from 'vite';
import { defineConfig } from 'vitest/config';
import react from '@vitejs/plugin-react';
import salesforce from '@salesforce/vite-plugin-ui-bundle';
import codegen from 'vite-plugin-graphql-codegen';
// Shared with PW_Portal: maps the shipped message catalog back to its JSON source.
import { jsonWithSourcemap } from '../../../../../../tools/vite/json-sourcemap.ts';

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

export default defineConfig({
  base: './',
  plugins: [
    jsonWithSourcemap(resolve(__dirname, 'src')),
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
