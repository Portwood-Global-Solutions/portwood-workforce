#!/usr/bin/env node
// Retakes how-to article screenshots from a scratch org.
//
//   npm run docs:screenshots -- --org <alias> [--article <slug>]
//   (the script runs: node tests/journeys/run-docs-screenshots.ts)
//
// Runs with plain `node` (Node 22.18 or later strips the types).
// Each article has a capture file at tests/journeys/docs/<slug>.docs.ts.
// The org login URL is fetched inside the test run from the Salesforce CLI and
// never stored. After a run, check the pictures, then run npm run docs:lint and
// npm run generate (which rebuilds the in-app help).

import { spawnSync } from 'node:child_process';
import { existsSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const ROOT = join(HERE, '..', '..');
const ALIAS = /^[A-Za-z0-9._@-]+$/;
const SLUG = /^[a-z0-9]+(?:-[a-z0-9]+)*$/;

interface Args {
    org: string;
    article: string;
    help: boolean;
}

function readArgs(argv: string[]): Args {
    const args: Args = { org: '', article: '', help: false };
    for (let i = 0; i < argv.length; i += 1) {
        const key = argv[i];
        const value = argv[i + 1] ?? '';
        if (key === '--org') {
            args.org = value;
            i += 1;
        } else if (key === '--article') {
            args.article = value;
            i += 1;
        } else if (key === '--help' || key === '-h') {
            args.help = true;
        } else {
            fail(`Unknown option "${key}".`);
        }
    }
    return args;
}

function fail(message: string): never {
    process.stderr.write(`${message}\nUsage: npm run docs:screenshots -- --org <alias> [--article <slug>]\n`);
    process.exit(2);
}

const args = readArgs(process.argv.slice(2));
if (args.help) {
    process.stdout.write('Usage: npm run docs:screenshots -- --org <alias> [--article <slug>]\n');
    process.exit(0);
}
if (!ALIAS.test(args.org)) {
    fail('Give the scratch org alias with --org.');
}
if (args.article) {
    if (!SLUG.test(args.article)) {
        fail(`"${args.article}" is not an article slug.`);
    }
    if (!existsSync(join(HERE, 'docs', `${args.article}.docs.ts`))) {
        fail(`No capture file for "${args.article}". Add tests/journeys/docs/${args.article}.docs.ts.`);
    }
}

const playwrightArgs = [
    'playwright',
    'test',
    '--config',
    join('tests', 'journeys', 'playwright.config.ts'),
    '--project',
    'docs'
];
if (args.article) {
    playwrightArgs.push('--grep', `@article:${args.article}(\\s|$)`);
}

const result = spawnSync('npx', playwrightArgs, {
    cwd: ROOT,
    stdio: 'inherit',
    env: { ...process.env, PW_ORG_ALIAS: args.org }
});
if (result.status === 0) {
    process.stdout.write(
        '\nScreenshots saved under docs/how-to/images/. Next: npm run docs:lint, then npm run generate.\n'
    );
}
process.exit(result.status ?? 1);
