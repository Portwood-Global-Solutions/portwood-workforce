#!/usr/bin/env node
// Leases a scratch org from the Dev Hub, or returns the live org already leased under that name.
//
//   node scripts/pool/lease.ts --name <name> [--duration-days 1] [--definition config/project-scratch-def.json]
//                              [--dev-hub <alias>] [--reserve 2] [--github-output]
//
// Checks the Dev Hub limits first and refuses when fewer than --reserve active orgs (default 2)
// or no daily creations are left, so a busy day never starves CI. Prints the org alias.

import { appendFileSync, mkdirSync } from 'node:fs';
import { join } from 'node:path';
import { PACKAGE_DIRS, REPO_ROOT, fail, readArgs, sf, stringArg } from '../lib/common.ts';
import {
    DEFAULT_DEFINITION,
    aliasFor,
    checkName,
    devHubArgs,
    isExpired,
    readLeases,
    scratchLimits,
    writeLeases,
    type Lease
} from './lib.ts';

const args = readArgs(process.argv.slice(2));
const name = checkName(stringArg(args, 'name'));
const alias = aliasFor(name);
const devHub = stringArg(args, 'dev-hub');
const durationDays = Number(stringArg(args, 'duration-days', '1'));
const definition = stringArg(args, 'definition', DEFAULT_DEFINITION) ?? DEFAULT_DEFINITION;
const reserve = Number(stringArg(args, 'reserve', '2'));

if (!Number.isInteger(durationDays) || durationDays < 1 || durationDays > 30) {
    fail('--duration-days must be a whole number from 1 to 30.');
}

function report(lease: Lease, reused: boolean): void {
    process.stdout.write(`${lease.alias}\n`);
    process.stderr.write(`${reused ? 'Reusing' : 'Leased'} ${lease.alias} (expires ${lease.expiresAt}).\n`);
    if (args['github-output'] && process.env.GITHUB_OUTPUT) {
        appendFileSync(process.env.GITHUB_OUTPUT, `alias=${lease.alias}\n`);
    }
}

const leases = readLeases();
const existing = leases.find((lease) => lease.name === name);
if (existing && !isExpired(existing)) {
    const display = sf<{ alias?: string }>(['org', 'display', '--target-org', existing.alias]);
    if (display.status === 0) {
        report(existing, true);
        process.exit(0);
    }
}

for (const limit of scratchLimits(devHub)) {
    const needed = limit.name === 'ActiveScratchOrgs' ? reserve : 1;
    process.stderr.write(`${limit.name}: ${limit.remaining} of ${limit.max} left.\n`);
    if (limit.remaining < needed) {
        fail(`Not enough ${limit.name} left (${limit.remaining}; need ${needed}). Release an org or try later.`);
    }
}

// sfdx-project.json lists every package folder; git keeps no empty folders.
for (const folder of PACKAGE_DIRS) {
    mkdirSync(join(REPO_ROOT, folder, 'main', 'default'), { recursive: true });
}

process.stderr.write(`Creating ${alias} from ${definition} for ${durationDays} day(s)...\n`);
const created = sf<{ orgId?: string }>([
    'org',
    'create',
    'scratch',
    '--definition-file',
    definition,
    '--alias',
    alias,
    '--duration-days',
    String(durationDays),
    '--wait',
    '30',
    ...devHubArgs(devHub)
]);
if (created.status !== 0) {
    fail(`Could not create ${alias}: ${created.message}`);
}

const now = new Date();
const lease: Lease = {
    name,
    alias,
    createdAt: now.toISOString(),
    expiresAt: new Date(now.getTime() + durationDays * 24 * 60 * 60 * 1000).toISOString(),
    definition
};
writeLeases([...leases.filter((other) => other.name !== name), lease]);
report(lease, false);
