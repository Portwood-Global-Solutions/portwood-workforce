#!/usr/bin/env node
// Shows the leased scratch orgs and the Dev Hub's scratch org limits.
//
//   node scripts/pool/status.ts [--dev-hub <alias>] [--no-limits]

import { readArgs, stringArg } from '../lib/common.ts';
import { isExpired, poolFile, readLeases, scratchLimits } from './lib.ts';

const args = readArgs(process.argv.slice(2));
const leases = readLeases();

process.stdout.write(`Lease file: ${poolFile()}\n`);
if (leases.length === 0) {
    process.stdout.write('No leased orgs.\n');
} else {
    for (const lease of [...leases].sort((a, b) => a.createdAt.localeCompare(b.createdAt))) {
        const state = isExpired(lease) ? 'EXPIRED' : 'active ';
        process.stdout.write(
            `  ${state}  ${lease.alias.padEnd(30)} created ${lease.createdAt}  expires ${lease.expiresAt}\n`
        );
    }
}
if (!args['no-limits']) {
    for (const limit of scratchLimits(stringArg(args, 'dev-hub'))) {
        process.stdout.write(`${limit.name}: ${limit.remaining} of ${limit.max} left\n`);
    }
}
