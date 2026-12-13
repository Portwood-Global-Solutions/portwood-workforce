#!/usr/bin/env node
// Seeds a Salesforce org with realistic, plainly fake Portwood Workforce data.
//
//   node tools/sample-data/index.ts --target-org <alias> [--size demo|regression|volume] [--seed <text>]
//   node tools/sample-data/index.ts --target-org <alias> --reset      remove what this tool made, then load again
//   node tools/sample-data/index.ts --target-org <alias> --remove     remove what this tool made, and stop
//   node tools/sample-data/index.ts --generate-only [--out <folder>]  write the tree files and a plan, load nothing
//
// See docs/build/sample-data.md.

import { mkdirSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { generate } from './generate.ts';
import type { Dataset } from './generate.ts';
import { bypassOff, bypassOn, loadDataset } from './load.ts';
import type { Log } from './load.ts';
import { findSampleRecords, foundCount } from './find.ts';
import type { Found } from './find.ts';
import { defaultOutHome, idsByType, manifestPath, readManifest, removeManifest, saveManifest } from './manifest.ts';
import type { Manifest } from './manifest.ts';
import { describeObjects, orgInfo } from './org.ts';
import type { OrgInfo } from './org.ts';
import { DEFAULT_PLAN, readPlan } from './plan.ts';
import type { Plan } from './plan.ts';
import { preflight } from './preflight.ts';
import { removeRecords } from './remove.ts';
import { SIZES, countsFor } from './sizes.ts';
import type { Size } from './sizes.ts';
import { writeTreeFiles } from './tree.ts';
import { formatReport, verifyLoad } from './verify.ts';

const HELP = `Seeds an org with Portwood Workforce sample data.

Options
  -o, --target-org <alias>   Org to load (scratch orgs and sandboxes only, unless --allow-any-org)
  --size <size>              demo (default), regression, or volume
  --seed <text>              Same seed, same data (default: portwood)
  --reset                    Remove the records this tool made in the org, then load fresh
  --remove                   Remove the records this tool made in the org, and load nothing
                             (both find the records by their sample key, PW_Seed_Ref__c, so they
                             work without the local manifest)
  --generate-only            Write tree-import files and a plan, and load nothing
  --out <folder>             Where to write files (default: a folder in the system temp folder)
  --today <YYYY-MM-DD>       Day the dates count from (default: today)
  --time-zone <zone>         Time zone for shift and event hours (default: the loading user's)
  --concurrency <n>          Requests at a time (default: 6)
  --no-verify                Skip the check that every record and link made it in
  --plan <file>              Sample-data plan (default: score/model/generated/sample-data-plan.json)
  --allow-any-org            Allow an org that is not a scratch org or sandbox
  -h, --help                 Show this help
`;

interface Options {
    readonly targetOrg?: string;
    readonly size: Size;
    readonly seed: string;
    readonly reset: boolean;
    readonly remove: boolean;
    readonly generateOnly: boolean;
    readonly out?: string;
    readonly today?: string;
    readonly timeZone?: string;
    readonly concurrency: number;
    readonly verify: boolean;
    readonly plan: string;
    readonly allowAnyOrg: boolean;
    readonly help: boolean;
}

class UsageError extends Error {}

function readOptions(argv: string[]): Options {
    const { values } = parseArgs({
        args: argv,
        options: {
            'target-org': { type: 'string', short: 'o' },
            size: { type: 'string', default: 'demo' },
            seed: { type: 'string', default: 'portwood' },
            reset: { type: 'boolean', default: false },
            remove: { type: 'boolean', default: false },
            'generate-only': { type: 'boolean', default: false },
            out: { type: 'string' },
            today: { type: 'string' },
            'time-zone': { type: 'string' },
            concurrency: { type: 'string', default: '6' },
            'no-verify': { type: 'boolean', default: false },
            plan: { type: 'string', default: DEFAULT_PLAN },
            'allow-any-org': { type: 'boolean', default: false },
            help: { type: 'boolean', short: 'h', default: false }
        },
        strict: true
    });
    const size = values.size as Size;
    if (!SIZES.includes(size)) {
        throw new UsageError(`--size must be one of ${SIZES.join(', ')}.`);
    }
    if (values.today !== undefined && !/^\d{4}-\d{2}-\d{2}$/.test(values.today)) {
        throw new UsageError('--today must look like 2027-01-15.');
    }
    const concurrency = Number(values.concurrency);
    if (!Number.isInteger(concurrency) || concurrency < 1 || concurrency > 20) {
        throw new UsageError('--concurrency must be a whole number from 1 to 20.');
    }
    return {
        targetOrg: values['target-org'],
        size,
        seed: values.seed ?? 'portwood',
        reset: values.reset === true,
        remove: values.remove === true,
        generateOnly: values['generate-only'] === true,
        out: values.out === undefined ? undefined : resolve(values.out),
        today: values.today,
        timeZone: values['time-zone'],
        concurrency,
        verify: values['no-verify'] !== true,
        plan: resolve(values.plan ?? DEFAULT_PLAN),
        allowAnyOrg: values['allow-any-org'] === true,
        help: values.help === true
    };
}

const log: Log = (line) => process.stdout.write(`${line}\n`);

function todayIn(timeZone: string): string {
    return new Intl.DateTimeFormat('en-CA', { timeZone, year: 'numeric', month: '2-digit', day: '2-digit' }).format(
        new Date()
    );
}

function seconds(since: number): string {
    return `${((Date.now() - since) / 1000).toFixed(1)} s`;
}

function countsLine(dataset: Dataset): string {
    return [...dataset.byType.entries()].map(([type, records]) => `${type} ${records.length}`).join(', ');
}

function build(options: Options, plan: Plan, timeZone: string): Dataset {
    return generate({
        plan,
        counts: countsFor(plan, options.size),
        seed: options.seed,
        size: options.size,
        today: options.today ?? todayIn(timeZone),
        timeZone
    });
}

function runFolder(options: Options, dataset: Dataset): string {
    const stamp = new Date().toISOString().replace(/[:.]/g, '-');
    return options.out ?? join(defaultOutHome(), `${options.size}-${options.seed}-${dataset.today}-${stamp}`);
}

function generateOnly(options: Options, plan: Plan): number {
    const dataset = build(options, plan, options.timeZone ?? 'America/Chicago');
    const folder = runFolder(options, dataset);
    const planFile = writeTreeFiles(dataset, plan, folder);
    log(`Made ${dataset.records.length} records (${options.size}, seed "${options.seed}", ${dataset.today}).`);
    log(countsLine(dataset));
    dataset.notes.forEach((note) => log(`Note: ${note}`));
    log(`Tree files and plan: ${planFile}`);
    log('Fields that take the loading user (owners, reviewers) are left out of these files; the loader fills them.');
    return 0;
}

function stamp(): string {
    return new Date().toISOString().replace(/[:.]/g, '-');
}

/** Record Ids to remove: what the org says the tool made, plus what the manifest remembers. */
function removalTargets(found: Found, manifest: Manifest | undefined): Map<string, string[]> {
    const targets = new Map<string, Set<string>>();
    const add = (type: string, ids: readonly string[]): void => {
        const set = targets.get(type) ?? new Set<string>();
        ids.forEach((id) => set.add(id));
        targets.set(type, set);
    };
    found.ids.forEach((ids, type) => add(type, ids));
    if (manifest !== undefined) {
        idsByType(manifest).forEach((ids, type) => add(type, ids));
    }
    return new Map([...targets].filter(([, ids]) => ids.size > 0).map(([type, ids]) => [type, [...ids]]));
}

async function findInOrg(org: OrgInfo, plan: Plan, options: Options, label: string): Promise<Found> {
    const started = Date.now();
    const workDir = join(options.out ?? defaultOutHome(), `${label}-${stamp()}`);
    mkdirSync(workDir, { recursive: true });
    const found = await findSampleRecords(org, plan, workDir);
    log(`Found ${foundCount(found)} records this tool made in the org, by sample key (${seconds(started)}).`);
    found.problems.forEach((problem) => log(`  Could not look in ${problem}`));
    return found;
}

async function removeExisting(
    org: OrgInfo,
    manifest: Manifest,
    targets: ReadonlyMap<string, readonly string[]>,
    plan: Plan,
    options: Options
): Promise<boolean> {
    const started = Date.now();
    await bypassOn(org, manifest, log);
    let problems: string[];
    try {
        const workDir = join(options.out ?? defaultOutHome(), `remove-${stamp()}`);
        problems = await removeRecords(org, targets, manifest, plan, options.concurrency, workDir, log);
    } finally {
        await bypassOff(org, manifest, log);
    }
    if (problems.length > 0) {
        log(`Could not remove some records; run --remove again after fixing the cause (${manifestPath(org.orgId)}):`);
        problems.slice(0, 20).forEach((problem) => log(`  ${problem}`));
        return false;
    }
    log(`Removed in ${seconds(started)}.`);
    const after = await findInOrg(org, plan, options, 'check');
    if (foundCount(after) > 0 || after.problems.length > 0) {
        log(`${foundCount(after)} records with a sample key are still in the org.`);
        return false;
    }
    removeManifest(org.orgId);
    return true;
}

async function seed(options: Options, plan: Plan): Promise<number> {
    if (options.targetOrg === undefined) {
        throw new UsageError('Give --target-org <alias>, or use --generate-only.');
    }
    const org = await orgInfo(options.targetOrg);
    if (!org.isScratch && !org.isSandbox && !options.allowAnyOrg) {
        throw new UsageError(`${org.alias} is not a scratch org or sandbox. Add --allow-any-org if you mean it.`);
    }
    const existing = readManifest(org.orgId);
    if (existing?.bypass !== undefined) {
        log('An earlier run stopped with Portwood triggers off. Turning them back on.');
        await bypassOff(org, existing, log);
    }
    const found = await findInOrg(org, plan, options, 'find');
    const targets = removalTargets(found, existing);
    const total = [...targets.values()].reduce((sum, ids) => sum + ids.length, 0);
    if (total > 0 && !options.reset && !options.remove) {
        throw new UsageError(
            `${org.alias} already has sample data from this tool (${total} records). ` +
                'Run with --reset to replace it, or --remove to take it out.'
        );
    }
    if (options.reset || options.remove) {
        if (found.problems.length > 0) {
            log('Stopped: the tool could not look in every object, so it cannot be sure it finds all its records.');
            return 1;
        }
        if (total > 0) {
            const manifest: Manifest = existing ?? {
                version: 1,
                orgId: org.orgId,
                size: options.size,
                seed: options.seed,
                today: '',
                timeZone: '',
                startedAt: new Date().toISOString(),
                ids: {}
            };
            if (existing === undefined) {
                log('No local manifest for this org: removing the records found by sample key.');
            }
            if (!(await removeExisting(org, manifest, targets, plan, options))) {
                return 1;
            }
        } else {
            removeManifest(org.orgId);
            log('Nothing to remove: this tool has no records in the org.');
        }
        if (options.remove) {
            return 0;
        }
    }

    const timeZone = options.timeZone ?? org.timeZone;
    let started = Date.now();
    const dataset = build(options, plan, timeZone);
    const folder = runFolder(options, dataset);
    mkdirSync(folder, { recursive: true });
    writeTreeFiles(dataset, plan, folder, org.userId);
    log(
        `Made ${dataset.records.length} records (${options.size}, seed "${options.seed}", ${dataset.today}, ${timeZone}) in ${seconds(started)}.`
    );
    log(`Files: ${folder}`);
    dataset.notes.forEach((note) => log(`Note: ${note}`));

    started = Date.now();
    let bodies = 0;
    const describes = await describeObjects(org.alias, [...dataset.byType.keys()], (_index, body) => {
        bodies += 1;
        const file = join(folder, `describe-${bodies}.json`);
        writeFileSync(file, body);
        return file;
    });
    const checks = preflight(dataset, describes, plan);
    log(`Checked ${describes.size} objects in the org in ${seconds(started)}.`);
    if (checks.skipped.length > 0) {
        log(`Left out ${checks.skipped.length} field values the org will not take:`);
        checks.skipped.forEach((line) => log(`  ${line}`));
    }
    if (checks.errors.length > 0) {
        log('Cannot load:');
        checks.errors.forEach((line) => log(`  ${line}`));
        return 1;
    }

    const manifest: Manifest = {
        version: 1,
        orgId: org.orgId,
        size: options.size,
        seed: options.seed,
        today: dataset.today,
        timeZone,
        startedAt: new Date().toISOString(),
        ids: {}
    };
    saveManifest(manifest);
    started = Date.now();
    await bypassOn(org, manifest, log);
    try {
        await loadDataset({
            org,
            dataset,
            plan,
            describes,
            manifest,
            concurrency: options.concurrency,
            workDir: join(folder, 'requests'),
            log
        });
    } finally {
        await bypassOff(org, manifest, log);
    }
    manifest.finishedAt = new Date().toISOString();
    saveManifest(manifest);
    log(`Loaded ${Object.keys(manifest.ids).length} records in ${seconds(started)}.`);

    if (!options.verify) {
        return 0;
    }
    started = Date.now();
    const report = await verifyLoad(org, dataset, manifest, plan, describes, options.concurrency);
    log(formatReport(report));
    report.problems.slice(0, 20).forEach((problem) => log(`  ${problem}`));
    log(report.ok ? `Every record and link checks out (${seconds(started)}).` : 'The check found problems.');
    return report.ok ? 0 : 1;
}

export async function main(argv: string[]): Promise<number> {
    let options: Options;
    try {
        options = readOptions(argv);
    } catch (error) {
        process.stderr.write(`${(error as Error).message}\n\n${HELP}`);
        return 2;
    }
    if (options.help) {
        process.stdout.write(HELP);
        return 0;
    }
    const started = Date.now();
    try {
        const plan = readPlan(options.plan);
        const code = options.generateOnly ? generateOnly(options, plan) : await seed(options, plan);
        log(`Done in ${seconds(started)}.`);
        return code;
    } catch (error) {
        process.stderr.write(`${error instanceof Error ? error.message : String(error)}\n`);
        return error instanceof UsageError ? 2 : 1;
    }
}

if (process.argv[1] && fileURLToPath(import.meta.url) === resolve(process.argv[1])) {
    process.exitCode = await main(process.argv.slice(2));
}
