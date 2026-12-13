// Scratch org pool: leases are recorded in a file outside git, so a person or a CI job can
// lease an org, find it again, and release it. Runs with plain `node`.
//
// Alias convention: pw-<name>, for example pw-ci-123456-1 (a CI run) or pw-alex-shifts (a
// person's feature org). Build agents keep their own pwv-<track> orgs and do not use the pool.
//
// Lease file: $PW_POOL_FILE, else $RUNNER_TEMP/portwood-scratch-pool.json in GitHub Actions,
// else .portwood-workforce/scratch-pool.json in your home folder. It holds aliases and dates only.

import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { dirname, join } from 'node:path';
import { fail, sf } from '../lib/common.ts';

export const ALIAS_PREFIX = 'pw-';
export const DEFAULT_DEFINITION = 'config/project-scratch-def.json';

export interface Lease {
    name: string;
    alias: string;
    createdAt: string;
    expiresAt: string;
    definition: string;
}

interface PoolFile {
    leases: Lease[];
}

export interface Limit {
    name: string;
    max: number;
    remaining: number;
}

export function poolFile(): string {
    if (process.env.PW_POOL_FILE) {
        return process.env.PW_POOL_FILE;
    }
    if (process.env.RUNNER_TEMP) {
        return join(process.env.RUNNER_TEMP, 'portwood-scratch-pool.json');
    }
    return join(homedir(), '.portwood-workforce', 'scratch-pool.json');
}

export function readLeases(): Lease[] {
    const path = poolFile();
    if (!existsSync(path)) {
        return [];
    }
    return (JSON.parse(readFileSync(path, 'utf8')) as PoolFile).leases ?? [];
}

export function writeLeases(leases: Lease[]): void {
    const path = poolFile();
    mkdirSync(dirname(path), { recursive: true });
    writeFileSync(path, `${JSON.stringify({ leases } satisfies PoolFile, null, 2)}\n`);
}

/** Lease names become aliases, so keep them to letters, digits, and dashes. */
export function checkName(name: string | undefined): string {
    if (!name || !/^[a-z0-9][a-z0-9-]{0,40}$/i.test(name)) {
        return fail('Give a lease name of letters, digits, and dashes: --name <name>');
    }
    return name.toLowerCase();
}

export function aliasFor(name: string): string {
    return `${ALIAS_PREFIX}${name}`;
}

/** Dev Hub flags: the given alias, else $PW_DEV_HUB, else the sf CLI default Dev Hub. */
export function devHubArgs(devHub: string | undefined): string[] {
    const hub = devHub ?? process.env.PW_DEV_HUB;
    return hub ? ['--target-dev-hub', hub] : [];
}

/** Reads the Dev Hub's scratch org limits (ActiveScratchOrgs, DailyScratchOrgs). */
export function scratchLimits(devHub: string | undefined): Limit[] {
    const hub = devHub ?? process.env.PW_DEV_HUB;
    const args = ['org', 'list', 'limits', ...(hub ? ['--target-org', hub] : [])];
    const run = sf<Limit[]>(args);
    if (run.status !== 0 || !run.result) {
        return fail(`Could not read the Dev Hub limits: ${run.message}`);
    }
    return run.result.filter((limit) => limit.name === 'ActiveScratchOrgs' || limit.name === 'DailyScratchOrgs');
}

export function isExpired(lease: Lease, now = new Date()): boolean {
    return new Date(lease.expiresAt).getTime() <= now.getTime();
}
