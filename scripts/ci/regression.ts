#!/usr/bin/env node
// Runs the regression scripts (CLAUDE.md standing rule 13, build rule 4).
//
//   npm run regression                                  the whole suite, in the org named by PW_TARGET_ORG
//   npm run regression -- --card <ID>[,<ID>...]         one card's scripts (repeat --card or join with commas)
//   npm run regression -- --org <alias>                 an org that already has core and portal deployed
//   npm run regression -- --fresh [--keep]              a new scratch org, deleted afterwards unless --keep
//
// Options
//   --fresh                 create a scratch org from config/project-scratch-def.json for --duration-days
//                           (default 1), build the Console and portal, deploy force-app/core and
//                           force-app/portal, then force-app/scratch-only (never packaged; A34), and
//                           delete the org at the end unless --keep
//   --alias <alias>         alias for the --fresh org (default pw-regression-<time>)
//   --dev-hub <alias>       Dev Hub for --fresh (default $PW_DEV_HUB, else the CLI's default Dev Hub)
//   --org <alias>           an existing org (default $PW_TARGET_ORG); its sample data is reloaded with --reset
//   --no-seed               do not load sample data
//   --project api|ui        run only regression-api or regression-ui
//   --workers <n>           Playwright workers (default 2)
//   --apex / --no-apex      run every local Apex test with the coverage gate (scripts/ci/apex-tests.ts)
//                           after the deploy; on by default with --fresh, off by default with --org
//
// Every run assigns the admin access (the PW_Admin permission set group and the PW_Demographics
// permission set) to the org's user when it is missing, makes or reuses the staff persona users
// (tests/regression/lib/personas.ts), gives the portal site's guest user the PW_Guest permission set
// when it lacks it, loads the sample data at the regression size, runs the nightly hours rollup once
// so Contact totals are filled, then runs the Playwright projects
// regression-api and regression-ui over tests/regression/**, filtered by the @card:<ID> tags in the
// test titles. The HTML report is written to reports/regression/html (git ignores reports/). The
// summary counts passed, failed, and fixme tests (fixme marks a scenario not built yet;
// tests/regression/README.md). No step prints a session or a login address.

import { spawnSync } from 'node:child_process';
import { existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { loadCards } from '../../tools/generators/contracts/lib/tasks.ts';
import { SpecError, chooseSpecs } from './regression-specs.ts';
import { devHubArgs } from '../pool/lib.ts';
import { PACKAGE_DIRS, REPO_ROOT, sf } from '../lib/common.ts';
import { DEFAULT_PERSONAS, describeResult, ensurePersonas } from '../../tests/regression/lib/personas.ts';
import { mailboxSwitch } from '../../tests/regression/lib/mailbox.ts';

const CONSOLE = 'force-app/core/main/default/uiBundles/PW_Console';
const PORTAL = 'force-app/portal/main/default/uiBundles/PW_Portal';
/** Metadata for scratch orgs and CI only, never packaged (A34). Deployed after core and portal. */
const SCRATCH_ONLY = 'force-app/scratch-only';
/** The portal site whose guest user gets PW_Guest, and the nightly job run once after the seed. */
const PORTAL_SITE = 'PW_Volunteer_Portal';
const GUEST_SET = 'PW_Guest';
const ROLLUP_JOB = 'PW_HoursRollupJob';
const ROLLUP_TRIES = 60;
const CONFIG = 'tests/regression/playwright.config.ts';
const RESULTS = join(REPO_ROOT, 'reports', 'regression', 'results.json');
const DEFINITION = 'config/project-scratch-def.json';
/** Admin access: PW_Admin ships as a permission set group, PW_Demographics as a plain set added on top. */
const ADMIN_GROUPS = ['PW_Admin'];
const ADMIN_SETS = ['PW_Demographics'];
const GROUP_READY_TRIES = 30;
const ALIAS = /^[A-Za-z0-9._@-]+$/;
const CARD_ID = /^[A-Z][A-Z0-9]*-\d{3}$/;
const PROJECTS: Record<string, string> = { api: 'regression-api', ui: 'regression-ui' };

interface Options {
    cards: string[];
    org?: string;
    fresh: boolean;
    keep: boolean;
    alias?: string;
    devHub?: string;
    durationDays: number;
    seed: boolean;
    project?: string;
    workers?: string;
    apex?: boolean;
}

class UsageError extends Error {}

function readOptions(argv: string[]): Options {
    const options: Options = { cards: [], fresh: false, keep: false, durationDays: 1, seed: true };
    const value = (index: number, name: string): string => {
        const next = argv[index + 1];
        if (next === undefined || next.startsWith('--')) {
            throw new UsageError(`${name} needs a value.`);
        }
        return next;
    };
    for (let i = 0; i < argv.length; i += 1) {
        const arg = argv[i];
        switch (arg) {
            case '--card':
                options.cards.push(
                    ...value(i, arg)
                        .split(/[\s,]+/)
                        .filter(Boolean)
                );
                i += 1;
                break;
            case '--org':
                options.org = value(i, arg);
                i += 1;
                break;
            case '--alias':
                options.alias = value(i, arg);
                i += 1;
                break;
            case '--dev-hub':
                options.devHub = value(i, arg);
                i += 1;
                break;
            case '--duration-days':
                options.durationDays = Number(value(i, arg));
                i += 1;
                break;
            case '--project':
                options.project = value(i, arg);
                i += 1;
                break;
            case '--workers':
                options.workers = value(i, arg);
                i += 1;
                break;
            case '--fresh':
                options.fresh = true;
                break;
            case '--keep':
                options.keep = true;
                break;
            case '--no-seed':
                options.seed = false;
                break;
            case '--apex':
                options.apex = true;
                break;
            case '--no-apex':
                options.apex = false;
                break;
            default:
                throw new UsageError(`Unknown option "${arg}".`);
        }
    }
    for (const card of options.cards) {
        if (!CARD_ID.test(card)) {
            throw new UsageError(`"${card}" is not a card ID like HRS-005.`);
        }
    }
    if (options.project && !PROJECTS[options.project]) {
        throw new UsageError('--project is api or ui.');
    }
    if (!Number.isInteger(options.durationDays) || options.durationDays < 1 || options.durationDays > 30) {
        throw new UsageError('--duration-days is a whole number from 1 to 30.');
    }
    if (options.workers && !/^\d+$/.test(options.workers)) {
        throw new UsageError('--workers is a whole number.');
    }
    if (options.fresh && options.org) {
        throw new UsageError('Give --fresh or --org, not both.');
    }
    if (!options.fresh) {
        options.org ??= process.env.PW_TARGET_ORG;
        if (!options.org) {
            throw new UsageError('Name an org with --org <alias> (or PW_TARGET_ORG), or use --fresh.');
        }
    }
    for (const alias of [options.org, options.alias]) {
        if (alias !== undefined && !ALIAS.test(alias)) {
            throw new UsageError(`"${alias}" is not an org alias.`);
        }
    }
    return options;
}

const timings: Array<[string, number]> = [];

function phase<T>(name: string, work: () => T): T {
    const started = Date.now();
    process.stdout.write(`\n=== ${name}\n`);
    try {
        return work();
    } finally {
        timings.push([name, Date.now() - started]);
    }
}

function seconds(ms: number): string {
    const total = Math.round(ms / 1000);
    return total >= 60 ? `${Math.floor(total / 60)} min ${total % 60} s` : `${total} s`;
}

/** Runs a command with its output shown. Never used for a command whose output holds a session. */
function run(command: string, args: string[], cwd = REPO_ROOT, env: NodeJS.ProcessEnv = process.env): number {
    const result = spawnSync(command, args, { cwd, stdio: 'inherit', env });
    return result.status ?? 1;
}

function must(status: number, what: string): void {
    if (status !== 0) {
        throw new Error(`${what} failed.`);
    }
}

/** The spec files of the chosen cards, or every card's when none is chosen (scripts/ci/regression-specs.ts). */
function specFiles(cardIds: string[]): string[] {
    try {
        const choice = chooseSpecs(loadCards(REPO_ROOT).cards, cardIds, (path) => existsSync(join(REPO_ROOT, path)));
        if (choice.skipped.length > 0) {
            process.stdout.write(
                `${choice.skipped.length} card(s) name no regression scripts (catch-up cards do their covered cards' scripts): ${choice.skipped.join(', ')}\n`
            );
        }
        return choice.files;
    } catch (error) {
        if (error instanceof SpecError) {
            throw new UsageError(error.message);
        }
        throw error;
    }
}

function createOrg(options: Options): string {
    const alias = options.alias ?? `pw-regression-${new Date().toISOString().replace(/\D/g, '').slice(0, 12)}`;
    for (const folder of PACKAGE_DIRS) {
        mkdirSync(join(REPO_ROOT, folder, 'main', 'default'), { recursive: true });
    }
    process.stdout.write(`Creating ${alias} from ${DEFINITION} for ${options.durationDays} day(s)...\n`);
    const created = sf<{ orgId?: string }>([
        'org',
        'create',
        'scratch',
        '--definition-file',
        DEFINITION,
        '--alias',
        alias,
        '--duration-days',
        String(options.durationDays),
        '--wait',
        '30',
        ...devHubArgs(options.devHub)
    ]);
    if (created.status !== 0) {
        throw new Error(`Could not create the scratch org: ${created.message}`);
    }
    process.stdout.write(`Created ${alias}.\n`);
    return alias;
}

function buildBundles(): void {
    for (const [folder, name] of [
        [CONSOLE, 'Console'],
        [PORTAL, 'portal']
    ]) {
        const bundle = join(REPO_ROOT, folder);
        if (!existsSync(join(bundle, 'package.json'))) {
            continue;
        }
        if (!existsSync(join(bundle, 'node_modules'))) {
            must(run('npm', ['ci', '--no-audit', '--no-fund'], bundle), `Installing the ${name} dependencies`);
        }
        must(run('npm', ['run', 'build'], bundle), `Building the ${name}`);
    }
}

interface DeployResult {
    status?: string;
    numberComponentsDeployed?: number;
    details?: { componentFailures?: Array<{ fullName?: string; problem?: string }> | { fullName?: string } };
}

function deploy(alias: string): void {
    process.stdout.write('Deploying force-app/core and force-app/portal...\n');
    const result = sf<DeployResult>([
        'project',
        'deploy',
        'start',
        '--source-dir',
        'force-app/core',
        '--source-dir',
        'force-app/portal',
        '--target-org',
        alias,
        '--wait',
        '60'
    ]);
    if (result.status !== 0) {
        const failures = [result.result?.details?.componentFailures ?? []].flat() as Array<{
            fullName?: string;
            problem?: string;
        }>;
        const lines = failures.slice(0, 20).map((failure) => `  ${failure.fullName}: ${failure.problem}`);
        throw new Error(`The deploy failed: ${result.message}\n${lines.join('\n')}`);
    }
    process.stdout.write(`Deployed ${result.result?.numberComponentsDeployed ?? 0} components.\n`);
    deployScratchOnly(alias);
}

/** Files under a folder, ignoring READMEs (which keep an empty package directory in git). */
function hasMetadata(folder: string): boolean {
    if (!existsSync(folder)) {
        return false;
    }
    return readdirSync(folder, { recursive: true, withFileTypes: true }).some(
        (entry) => entry.isFile() && !/^README/i.test(entry.name)
    );
}

/**
 * Deploys force-app/scratch-only after core and portal (A34): metadata the package leaves out, such as
 * the Change Data Capture channel member for Outgoing Provider Request, which an org with every Change
 * Data Capture entity in use would refuse at install. Scratch orgs and CI get it; installs never do.
 */
function deployScratchOnly(alias: string): void {
    if (!hasMetadata(join(REPO_ROOT, SCRATCH_ONLY))) {
        process.stdout.write(`${SCRATCH_ONLY} has no metadata yet; skipped.\n`);
        return;
    }
    process.stdout.write(`Deploying ${SCRATCH_ONLY}...\n`);
    const result = sf<DeployResult>([
        'project',
        'deploy',
        'start',
        '--source-dir',
        SCRATCH_ONLY,
        '--target-org',
        alias,
        '--wait',
        '30'
    ]);
    if (result.status !== 0) {
        const failures = [result.result?.details?.componentFailures ?? []].flat() as Array<{
            fullName?: string;
            problem?: string;
        }>;
        const lines = failures.slice(0, 20).map((failure) => `  ${failure.fullName}: ${failure.problem}`);
        throw new Error(`The ${SCRATCH_ONLY} deploy failed: ${result.message}\n${lines.join('\n')}`);
    }
    process.stdout.write(`Deployed ${result.result?.numberComponentsDeployed ?? 0} scratch-only components.\n`);
}

interface Records<T> {
    records?: T[];
}

function query<T>(alias: string, soql: string): T[] {
    const result = sf<Records<T>>(['data', 'query', '--target-org', alias, '--query', soql]);
    if (result.status !== 0) {
        throw new Error(`A query in ${alias} failed: ${result.message}`);
    }
    return result.result?.records ?? [];
}

/** Waits until every group has finished recalculating after the deploy; a group is assignable only then. */
function readyGroups(alias: string): Map<string, string> {
    const names = ADMIN_GROUPS.map((name) => `'${name}'`).join(',');
    for (let attempt = 1; attempt <= GROUP_READY_TRIES; attempt += 1) {
        const groups = query<{ Id: string; DeveloperName: string; Status: string }>(
            alias,
            `SELECT Id, DeveloperName, Status FROM PermissionSetGroup WHERE DeveloperName IN (${names})`
        );
        const missing = ADMIN_GROUPS.filter((name) => !groups.some((group) => group.DeveloperName === name));
        if (missing.length > 0) {
            throw new Error(`${missing.join(' and ')} is not in ${alias}. Deploy force-app/core first.`);
        }
        if (groups.every((group) => group.Status === 'Updated')) {
            return new Map(groups.map((group) => [group.DeveloperName, group.Id]));
        }
        process.stdout.write(`Waiting for the permission set groups to finish recalculating (${attempt})...\n`);
        spawnSync('sleep', ['10']);
    }
    throw new Error(`The permission set groups in ${alias} did not finish recalculating.`);
}

function assignAdmin(alias: string): void {
    const user = sf<{ id?: string }>(['org', 'display', 'user', '--target-org', alias]);
    const userId = user.result?.id;
    if (!userId || !/^005\w{12,15}$/.test(userId)) {
        throw new Error(`Could not read the user of ${alias}.`);
    }
    const groups = readyGroups(alias);
    const held = new Set(
        query<{ PermissionSetGroupId?: string }>(
            alias,
            `SELECT PermissionSetGroupId FROM PermissionSetAssignment WHERE AssigneeId = '${userId}' AND PermissionSetGroupId != null`
        ).map((row) => row.PermissionSetGroupId)
    );
    for (const [name, groupId] of groups) {
        if (held.has(groupId)) {
            continue;
        }
        const created = sf([
            'data',
            'create',
            'record',
            '--sobject',
            'PermissionSetAssignment',
            '--values',
            `AssigneeId=${userId} PermissionSetGroupId=${groupId}`,
            '--target-org',
            alias
        ]);
        if (created.status !== 0) {
            throw new Error(`Could not assign the ${name} permission set group in ${alias}: ${created.message}`);
        }
    }
    const result = sf<{ successes?: unknown[]; failures?: Array<{ message?: string }> }>([
        'org',
        'assign',
        'permset',
        ...ADMIN_SETS.flatMap((name) => ['--name', name]),
        '--target-org',
        alias
    ]);
    // An assignment that already exists comes back as a "Duplicate" failure; that is fine.
    const failures = (result.result?.failures ?? []).filter((failure) => !/Duplicate/i.test(failure.message ?? ''));
    if (!result.result || failures.length > 0) {
        throw new Error(`Could not assign ${ADMIN_SETS.join(' and ')} in ${alias}.`);
    }
    process.stdout.write(
        `${ADMIN_GROUPS.join(', ')} (permission set group) and ${ADMIN_SETS.join(', ')} (permission set) assigned.\n`
    );
}

/**
 * Makes or reuses the staff persona users the most scenarios name; the rest are made when a script
 * first asks for one (the org has 5 Salesforce licenses). Prints counts only, never a username.
 */
function personas(alias: string): void {
    process.stdout.write(`${describeResult(ensurePersonas(alias, { names: DEFAULT_PERSONAS }))}\n`);
}

/**
 * Gives the portal site's guest user the PW_Guest permission set (Apex class access only), as the
 * install steps do, so guest scripts reach the PW_Guest*Resource classes. Grants nothing else.
 */
function guestAccess(alias: string): void {
    const sites = query<{ GuestUserId?: string }>(alias, `SELECT GuestUserId FROM Site WHERE Name = '${PORTAL_SITE}'`);
    const guestId = sites[0]?.GuestUserId;
    if (!guestId || !/^005\w{12,15}$/.test(guestId)) {
        process.stdout.write(`No ${PORTAL_SITE} site guest user; guest scripts will be refused.\n`);
        return;
    }
    const held = query<{ Id: string }>(
        alias,
        `SELECT Id FROM PermissionSetAssignment WHERE AssigneeId = '${guestId}' AND PermissionSet.Name = '${GUEST_SET}'`
    );
    if (held.length > 0) {
        process.stdout.write(`The site guest user already has ${GUEST_SET}.\n`);
        return;
    }
    const sets = query<{ Id: string }>(alias, `SELECT Id FROM PermissionSet WHERE Name = '${GUEST_SET}'`);
    if (!sets[0]) {
        throw new Error(`${GUEST_SET} is not in ${alias}. Deploy force-app/portal first.`);
    }
    const created = sf([
        'data',
        'create',
        'record',
        '--sobject',
        'PermissionSetAssignment',
        '--values',
        `AssigneeId=${guestId} PermissionSetId=${sets[0].Id}`,
        '--target-org',
        alias
    ]);
    if (created.status !== 0) {
        throw new Error(`Could not give the site guest user ${GUEST_SET}: ${created.message}`);
    }
    process.stdout.write(`${GUEST_SET} assigned to the site guest user.\n`);
}

/** Runs the nightly hours rollup once and waits for it, so Contact hour totals are filled. */
function rollup(alias: string): void {
    if (query(alias, `SELECT Id FROM ApexClass WHERE Name = '${ROLLUP_JOB}'`).length === 0) {
        process.stdout.write(`${ROLLUP_JOB} is not in ${alias} yet; skipped.\n`);
        return;
    }
    const started = new Date(Date.now() - 60_000).toISOString().replace(/\.\d{3}Z$/, 'Z');
    // Found by name, so this compiles in an org without the job.
    const folder = mkdtempSync(join(tmpdir(), 'pw-rollup-'));
    const file = join(folder, 'rollup.apex');
    writeFileSync(
        file,
        `Type job = Type.forName('${ROLLUP_JOB}');\n` +
            'if (job != null) { Database.executeBatch((Database.Batchable<SObject>) job.newInstance(), 200); }\n'
    );
    const ran = sf(['apex', 'run', '--file', file, '--target-org', alias]);
    rmSync(folder, { recursive: true, force: true });
    if (ran.status !== 0) {
        throw new Error(`Starting ${ROLLUP_JOB} failed: ${ran.message}`);
    }
    for (let attempt = 1; attempt <= ROLLUP_TRIES; attempt += 1) {
        const jobs = query<{ Status: string; NumberOfErrors: number }>(
            alias,
            `SELECT Status, NumberOfErrors FROM AsyncApexJob WHERE ApexClass.Name = '${ROLLUP_JOB}' ` +
                `AND JobType = 'BatchApex' AND CreatedDate >= ${started} ORDER BY CreatedDate DESC LIMIT 1`
        );
        const job = jobs[0];
        if (job && ['Completed', 'Failed', 'Aborted'].includes(job.Status)) {
            if (job.Status !== 'Completed' || job.NumberOfErrors > 0) {
                throw new Error(`${ROLLUP_JOB} ended ${job.Status} with ${job.NumberOfErrors} failed batches.`);
            }
            process.stdout.write(`${ROLLUP_JOB} finished.\n`);
            return;
        }
        spawnSync('sleep', ['5']);
    }
    throw new Error(`${ROLLUP_JOB} did not finish within ${(ROLLUP_TRIES * 5) / 60} minutes.`);
}

/** Every local Apex test, with the coverage gate on every class that has lines to cover. */
function apexTests(alias: string): void {
    must(run(process.execPath, ['scripts/ci/apex-tests.ts', '--org', alias]), 'The Apex tests and coverage gate');
}

function seed(alias: string, reset: boolean): void {
    const args = ['tools/sample-data/index.ts', '--target-org', alias, '--size', 'regression'];
    must(run(process.execPath, reset ? [...args, '--reset'] : args), 'Loading the sample data');
}

function runPlaywright(alias: string, options: Options, files: string[]): number {
    rmSync(join(REPO_ROOT, 'reports', 'regression'), { recursive: true, force: true });
    const args = ['playwright', 'test', '--config', CONFIG];
    const projects = options.project ? [PROJECTS[options.project]] : Object.values(PROJECTS);
    for (const project of projects) {
        args.push('--project', project ?? '');
    }
    if (options.workers) {
        args.push('--workers', options.workers);
    }
    if (options.cards.length > 0) {
        args.push('--grep', `@card:(?:${options.cards.join('|')})(?![\\w-])`);
        args.push(...files);
    }
    const full = options.cards.length === 0 ? { PW_REGRESSION_FULL: '1' } : {};
    return run('npx', args, REPO_ROOT, { ...process.env, ...full, PW_ORG_ALIAS: alias });
}

interface JsonTest {
    projectName?: string;
    status?: string;
    annotations?: Array<{ type?: string }>;
}

interface JsonSuite {
    suites?: JsonSuite[];
    specs?: Array<{ tests?: JsonTest[] }>;
}

/** Counts from Playwright's JSON report: passed, failed, flaky, fixme, and other skips per project. */
function summarize(): string[] {
    if (!existsSync(RESULTS)) {
        return ['No results file; Playwright did not run any test.'];
    }
    const report = JSON.parse(readFileSync(RESULTS, 'utf8')) as { suites?: JsonSuite[] };
    const counts = new Map<string, Record<string, number>>();
    const visit = (suite: JsonSuite): void => {
        for (const spec of suite.specs ?? []) {
            for (const test of spec.tests ?? []) {
                const project = test.projectName ?? '(none)';
                const row = counts.get(project) ?? { passed: 0, failed: 0, flaky: 0, fixme: 0, skipped: 0 };
                const fixme = (test.annotations ?? []).some((note) => note.type === 'fixme');
                const key =
                    test.status === 'expected'
                        ? 'passed'
                        : test.status === 'unexpected'
                          ? 'failed'
                          : test.status === 'flaky'
                            ? 'flaky'
                            : fixme
                              ? 'fixme'
                              : 'skipped';
                row[key] = (row[key] ?? 0) + 1;
                counts.set(project, row);
            }
        }
        for (const child of suite.suites ?? []) {
            visit(child);
        }
    };
    for (const suite of report.suites ?? []) {
        visit(suite);
    }
    return [...counts.entries()]
        .sort(([a], [b]) => a.localeCompare(b))
        .map(
            ([project, row]) =>
                `${project}: ${row.passed} passed, ${row.failed} failed, ${row.flaky} flaky, ` +
                `${row.fixme} fixme (not built yet), ${row.skipped} skipped`
        );
}

function main(argv: string[]): number {
    const started = Date.now();
    let options: Options;
    let files: string[];
    try {
        options = readOptions(argv);
        files = specFiles(options.cards);
    } catch (error) {
        process.stderr.write(
            `${(error as Error).message}\nUsage: npm run regression -- [--card <ID>] [--org <alias> | --fresh [--keep]]\n`
        );
        return 2;
    }
    if (files.length === 0) {
        process.stdout.write('\nNo regression scripts to run for these cards.\n');
        return 0;
    }
    let alias = options.org ?? '';
    let created = false;
    let status: number;
    try {
        if (options.fresh) {
            alias = phase('Create a scratch org', () => createOrg(options));
            created = true;
            phase('Build the Console and portal', buildBundles);
            phase('Deploy core and portal', () => deploy(alias));
        }
        if (options.apex ?? options.fresh) {
            phase('Apex tests and coverage gate', () => apexTests(alias));
        }
        phase('Assign admin access', () => assignAdmin(alias));
        phase('Staff persona users', () => personas(alias));
        phase('Portal guest access', () => guestAccess(alias));
        if (options.seed) {
            phase('Load sample data (regression size)', () => seed(alias, !options.fresh));
            phase('Nightly hours rollup', () => rollup(alias));
        }
        // Portwood email stays in the scratch mailbox while the scripts run (MSG-014), and goes out
        // again after, even when a script fails.
        const mailbox = phase('Scratch mailbox on', () => {
            const on = mailboxSwitch(alias, true);
            process.stdout.write(
                on
                    ? 'Portwood email is kept in the scratch mailbox.\n'
                    : 'This org has no scratch mailbox (deploy force-app/scratch-only); scripts that sign in will fail.\n'
            );
            return on;
        });
        try {
            status = phase('Run the regression scripts', () => runPlaywright(alias, options, files));
        } finally {
            if (mailbox) {
                phase('Scratch mailbox off', () => {
                    if (!mailboxSwitch(alias, false)) {
                        process.stdout.write('Could not turn the scratch mailbox off.\n');
                    }
                });
            }
        }
        process.stdout.write(`\n${summarize().join('\n')}\nHTML report: reports/regression/html/index.html\n`);
    } catch (error) {
        process.stderr.write(`\n${(error as Error).message}\n`);
        status = 1;
    } finally {
        if (created && !options.keep) {
            phase('Delete the scratch org', () => {
                const deleted = sf(['org', 'delete', 'scratch', '--target-org', alias, '--no-prompt']);
                process.stdout.write(deleted.status === 0 ? `Deleted ${alias}.\n` : `Could not delete ${alias}.\n`);
            });
        } else if (created) {
            process.stdout.write(`\nKept ${alias}. Rerun with: npm run regression -- --org ${alias}\n`);
        }
    }
    process.stdout.write('\nTimings\n');
    for (const [name, ms] of timings) {
        process.stdout.write(`  ${name.padEnd(36)} ${seconds(ms)}\n`);
    }
    process.stdout.write(`  ${'Total'.padEnd(36)} ${seconds(Date.now() - started)}\n`);
    process.stdout.write(status === 0 ? '\nRegression: green.\n' : '\nRegression: red.\n');
    return status;
}

process.exitCode = main(process.argv.slice(2));
