#!/usr/bin/env node
// Runs every generator: each tools/generators/<name>/index.ts, in name order.
//
//   node tools/run-generators.ts           write the generated files (npm run generate)
//   node tools/run-generators.ts --check   each generator fails on drift without writing (npm run generate:check)
//
// Every argument is passed to every generator, so each generator must accept --check.
// A new generator needs no registration: add tools/generators/<name>/index.ts.

import { spawnSync } from 'node:child_process';
import { existsSync, readdirSync } from 'node:fs';
import { dirname, join, relative, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const REPO_ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const GENERATORS_DIR = join(REPO_ROOT, 'tools', 'generators');

export function listGenerators(): string[] {
    if (!existsSync(GENERATORS_DIR)) {
        return [];
    }
    return readdirSync(GENERATORS_DIR, { withFileTypes: true })
        .filter((entry) => entry.isDirectory() && existsSync(join(GENERATORS_DIR, entry.name, 'index.ts')))
        .map((entry) => join(GENERATORS_DIR, entry.name, 'index.ts'))
        .sort();
}

export function main(args: string[]): number {
    const generators = listGenerators();
    if (generators.length === 0) {
        process.stdout.write('No generators found under tools/generators/.\n');
        return 0;
    }
    const failed: string[] = [];
    for (const generator of generators) {
        const name = relative(REPO_ROOT, generator);
        process.stdout.write(`\n> node ${name} ${args.join(' ')}\n`);
        const run = spawnSync(process.execPath, [generator, ...args], { cwd: REPO_ROOT, stdio: 'inherit' });
        if (run.status !== 0) {
            failed.push(name);
        }
    }
    if (failed.length > 0) {
        process.stderr.write(
            `\n${failed.length} generator(s) failed:\n${failed.map((name) => `  ${name}`).join('\n')}\n`
        );
        return 1;
    }
    process.stdout.write(`\nAll ${generators.length} generator(s) passed.\n`);
    return 0;
}

if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) {
    process.exitCode = main(process.argv.slice(2));
}
