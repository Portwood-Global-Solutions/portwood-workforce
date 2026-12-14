import js from '@eslint/js';
import { defineConfig } from 'eslint/config';
import tseslint from 'typescript-eslint';
import react from 'eslint-plugin-react';
import reactHooks from 'eslint-plugin-react-hooks';
import reactRefresh from 'eslint-plugin-react-refresh';
import jsxA11y from 'eslint-plugin-jsx-a11y';
import globals from 'globals';
// The rules both UI bundles share; this bundle passes in its own plugins.
import { uiBundleConfig } from '../../../../../../tools/lint/ui-bundle-eslint.js';

const kit = { js, tseslint, react, reactHooks, reactRefresh, jsxA11y, globals };

const folders = ['build', 'dist', 'coverage', 'node_modules'];
const ignores = folders.map(folder => `${folder}/**/*`);
ignores.push('src/api/graphql-operations-types.ts');

export default defineConfig(uiBundleConfig(kit, ignores));
