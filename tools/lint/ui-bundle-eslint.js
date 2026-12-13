// The ESLint rules both React UI bundles share (PW_Console and PW_Portal). Each bundle's
// eslint.config.js imports its own plugins and passes them in, so this file imports nothing and
// works from either bundle's node_modules.

/**
 * @param {object} kit the bundle's own imports: js (@eslint/js), tseslint (typescript-eslint),
 *   react, reactHooks, reactRefresh, jsxA11y (the eslint-plugin-* packages), and globals
 * @param {string[]} ignores paths the bundle leaves out
 * @returns the flat config array for defineConfig
 */
export function uiBundleConfig({ js, tseslint, react, reactHooks, reactRefresh, jsxA11y, globals }, ignores) {
    return [
        { ignores },
        // Config files and Node scripts
        {
            files: ['*.config.{js,ts}', 'scripts/**/*.ts', 'e2e/**/*.ts'],
            extends: [js.configs.recommended, tseslint.configs.recommended],
            languageOptions: {
                parser: tseslint.parser,
                ecmaVersion: 'latest',
                sourceType: 'module',
                globals: { ...globals.node }
            }
        },
        // App source
        {
            files: ['src/**/*.{ts,tsx}'],
            extends: [js.configs.recommended, tseslint.configs.recommended, jsxA11y.flatConfigs.recommended],
            languageOptions: {
                ecmaVersion: 'latest',
                sourceType: 'module',
                parserOptions: { ecmaFeatures: { jsx: true } },
                globals: { ...globals.browser }
            },
            plugins: {
                react,
                'react-hooks': reactHooks,
                'react-refresh': reactRefresh
            },
            rules: {
                ...react.configs.recommended.rules,
                ...reactHooks.configs.recommended.rules,
                'react/react-in-jsx-scope': 'off',
                'react/prop-types': 'off',
                // Every word a person reads comes from the message catalog (src/i18n).
                'react/jsx-no-literals': ['error', { noStrings: true, ignoreProps: true }],
                '@typescript-eslint/no-unused-vars': [
                    'error',
                    {
                        argsIgnorePattern: '^_',
                        varsIgnorePattern: '^_',
                        caughtErrorsIgnorePattern: '^_',
                        ignoreRestSiblings: true
                    }
                ],
                'no-console': 'error'
            },
            settings: { react: { version: 'detect' } }
        },
        // Tests may use literal text to find things on screen
        {
            files: ['src/**/*.test.{ts,tsx}', 'src/test/**/*.{ts,tsx}', 'src/**/testing/**/*.{ts,tsx}'],
            languageOptions: { globals: { ...globals.browser, ...globals.node } },
            rules: {
                'react/jsx-no-literals': 'off'
            }
        }
    ];
}
