#!/usr/bin/env node
// Releases a leased scratch org: deletes the org and drops the lease.
//
//   node scripts/pool/release.ts --name <name> [--keep-org] [--dev-hub <alias>]
//   node scripts/pool/release.ts --expired        drop every lease whose org has expired
//
// Deleting an org that is already gone is not an error, so CI can always run this last. The org's
// own sign-in knows its Dev Hub, so --dev-hub is accepted but not needed (sf org delete scratch
// takes no Dev Hub flag).

import { fail, readArgs, sf, stringArg } from '../lib/common.ts';
import { checkName, isExpired, readLeases, writeLeases } from './lib.ts';

const args = readArgs(process.argv.slice(2));
const leases = readLeases();

if (args.expired) {
    const expired = leases.filter((lease) => isExpired(lease));
    writeLeases(leases.filter((lease) => !isExpired(lease)));
    process.stdout.write(`Dropped ${expired.length} expired lease(s).\n`);
    process.exit(0);
}

const name = checkName(stringArg(args, 'name'));
const lease = leases.find((other) => other.name === name);
const alias = lease?.alias ?? `pw-${name}`;
if (!args['keep-org']) {
    const deleted = sf(['org', 'delete', 'scratch', '--target-org', alias, '--no-prompt']);
    if (deleted.status !== 0) {
        const gone = /no .*org|not found|expired|NamedOrgNotFound|no authorization/i.test(deleted.message);
        if (!gone) {
            fail(`Could not delete ${alias}: ${deleted.message}`);
        }
        process.stderr.write(`${alias} was already gone.\n`);
    } else {
        process.stderr.write(`Deleted ${alias}.\n`);
    }
}
writeLeases(leases.filter((other) => other.name !== name));
process.stdout.write(`Released ${alias}.\n`);
