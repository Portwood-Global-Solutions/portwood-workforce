// ESLint for the Node tooling: generators, scripts, docs tools, and Playwright journeys.
// Run from the repo root with `npm run lint`. The Salesforce code (LWC, React bundles) is
// linted by Code Analyzer and by each bundle's own config, so force-app is not linted here.
//
// This file is TypeScript and lives under tools/ so the root tsconfig.json covers it:
// Code Analyzer reads .js files as LWC and cannot parse a .ts file outside the project.

import js from '@eslint/js';
import globals from 'globals';
import tseslint from 'typescript-eslint';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const repoRoot = resolve(dirname(fileURLToPath(import.meta.url)), '../..');

export default tseslint.config(
    {
        basePath: repoRoot,
        ignores: [
            '**/node_modules/**',
            '.worktrees/**',
            '.sf/**',
            '.sfdx/**',
            'coverage/**',
            'dist/**',
            'playwright-report/**',
            'test-results/**',
            'force-app/**',
            'tools/code-analyzer/fixtures/**'
        ]
    },
    {
        basePath: repoRoot,
        files: ['**/*.ts'],
        extends: [js.configs.recommended, ...tseslint.configs.recommended],
        languageOptions: {
            ecmaVersion: 2023,
            sourceType: 'module',
            globals: { ...globals.node }
        },
        linterOptions: {
            noInlineConfig: true,
            reportUnusedDisableDirectives: 'error'
        },
        rules: {
            eqeqeq: ['error', 'always'],
            'no-console': 'off'
        }
    }
);
