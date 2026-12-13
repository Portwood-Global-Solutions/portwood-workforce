#!/usr/bin/env node
// Compares each persona's effective access in the generated metadata now with the access at a git
// ref, so a change to how permissions are assembled (such as splitting them into permission set
// groups) can prove it gives every persona the same access, or only the changes it meant to make.
//
//   node tools/generators/model/parity.ts --base origin/main
//   node tools/generators/model/parity.ts --base origin/main --allow score/model/access-changes.yaml
//
// A persona's access is everything its permission set grants, or, for a permission set group,
// everything the group's permission sets grant together. Each difference is sorted into one of:
//   added / removed   a grant on something that exists both before and after (a real change)
//   new               a grant on a field, object, or class that did not exist before
//   gone              a grant on something that no longer exists
// With --allow, every added or removed grant must be listed in the file with a reason, and every
// listed change must happen; the check exits 1 otherwise.
import { execFileSync } from 'node:child_process';
import { existsSync, readFileSync, readdirSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { parse } from 'yaml';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '../../..');
const PACKAGES = ['force-app/core/main/default', 'force-app/portal/main/default'];

type Reader = (path: string) => string | undefined;

function git(args: readonly string[]): string {
    return execFileSync('git', args, { cwd: ROOT, encoding: 'utf8', maxBuffer: 64 * 1024 * 1024 });
}

function blocks(xml: string, element: string): string[] {
    return [...xml.matchAll(new RegExp(`<${element}>([\\s\\S]*?)</${element}>`, 'g'))].map((match) => match[1] ?? '');
}

function value(block: string, element: string): string | undefined {
    return new RegExp(`<${element}>([^<]*)</${element}>`).exec(block)?.[1];
}

/** Every grant in one permission set file, as `kind|name|detail` keys. */
export function grantsIn(xml: string): Set<string> {
    const grants = new Set<string>();
    const letters: [string, string][] = [
        ['allowCreate', 'C'],
        ['allowRead', 'R'],
        ['allowEdit', 'E'],
        ['allowDelete', 'D'],
        ['viewAllRecords', 'V'],
        ['modifyAllRecords', 'M']
    ];
    for (const block of blocks(xml, 'objectPermissions')) {
        for (const [element, letter] of letters) {
            if (value(block, element) === 'true') {
                grants.add(`object|${value(block, 'object') ?? ''}|${letter}`);
            }
        }
    }
    for (const block of blocks(xml, 'fieldPermissions')) {
        const field = value(block, 'field') ?? '';
        if (value(block, 'readable') === 'true' || value(block, 'editable') === 'true') {
            grants.add(`field|${field}|read`);
        }
        if (value(block, 'editable') === 'true') {
            grants.add(`field|${field}|edit`);
        }
    }
    const enabled: [string, string, string, string][] = [
        ['classAccesses', 'apexClass', 'enabled', 'class'],
        ['pageAccesses', 'apexPage', 'enabled', 'page'],
        ['applicationVisibilities', 'application', 'visible', 'app'],
        ['userPermissions', 'name', 'enabled', 'userPermission'],
        ['customPermissions', 'name', 'enabled', 'customPermission'],
        ['customMetadataTypeAccesses', 'name', 'enabled', 'customMetadata'],
        ['customSettingAccesses', 'name', 'enabled', 'customSetting']
    ];
    for (const [element, nameElement, flag, kind] of enabled) {
        for (const block of blocks(xml, element)) {
            if (value(block, flag) === 'true') {
                grants.add(`${kind}|${value(block, nameElement) ?? ''}`);
            }
        }
    }
    for (const block of blocks(xml, 'tabSettings')) {
        grants.add(`tab|${value(block, 'tab') ?? ''}|${value(block, 'visibility') ?? ''}`);
    }
    return grants;
}

function findFile(read: Reader, folder: string, file: string): string | undefined {
    for (const root of PACKAGES) {
        const text = read(`${root}/${folder}/${file}`);
        if (text !== undefined) {
            return text;
        }
    }
    return undefined;
}

/** A persona's access: its permission set, or the union of its permission set group's sets. */
export function accessOf(read: Reader, apiName: string): Set<string> | undefined {
    const group = findFile(read, 'permissionsetgroups', `${apiName}.permissionsetgroup-meta.xml`);
    if (group !== undefined) {
        const result = new Set<string>();
        for (const member of [...group.matchAll(/<permissionSets>([^<]+)<\/permissionSets>/g)].map((m) => m[1] ?? '')) {
            const set = findFile(read, 'permissionsets', `${member}.permissionset-meta.xml`);
            if (set === undefined) {
                throw new Error(`${apiName} lists ${member}, which has no permission set file`);
            }
            for (const grant of grantsIn(set)) {
                result.add(grant);
            }
        }
        return result;
    }
    const set = findFile(read, 'permissionsets', `${apiName}.permissionset-meta.xml`);
    return set === undefined ? undefined : grantsIn(set);
}

/** The thing a grant is about (an object, a field, a class), and whether it exists in a file list. */
function subjectExists(grant: string, files: ReadonlySet<string>): boolean {
    const [kind = '', name = ''] = grant.split('|');
    const inPackage = (path: string): boolean => PACKAGES.some((root) => files.has(`${root}/${path}`));
    if (kind === 'object') {
        return !name.endsWith('__c') || inPackage(`objects/${name}/${name}.object-meta.xml`);
    }
    if (kind === 'field') {
        const [object = '', field = ''] = name.split('.');
        return !field.endsWith('__c') || inPackage(`objects/${object}/fields/${field}.field-meta.xml`);
    }
    if (kind === 'class') {
        return [...files].some((path) => path.endsWith(`/classes/${name}.cls`));
    }
    if (kind === 'customMetadata' || kind === 'customSetting') {
        return inPackage(`objects/${name}/${name}.object-meta.xml`);
    }
    return true;
}

interface Allowed {
    personas: string[];
    change: 'added' | 'removed';
    grants: string[];
    why: string;
}

function readAllowed(file: string): Allowed[] {
    const raw = parse(readFileSync(join(ROOT, file), 'utf8')) as { changes?: unknown };
    if (!Array.isArray(raw.changes)) {
        throw new Error(`${file}: expected a changes list`);
    }
    return raw.changes.map((item: Record<string, unknown>, index: number) => {
        const change = item['change'];
        if (change !== 'added' && change !== 'removed') {
            throw new Error(`${file}: changes[${index}].change must be added or removed`);
        }
        if (typeof item['why'] !== 'string' || item['why'].trim() === '') {
            throw new Error(`${file}: changes[${index}].why: say why`);
        }
        return {
            personas: (item['personas'] as string[] | undefined) ?? [],
            change,
            grants: (item['grants'] as string[] | undefined) ?? [],
            why: item['why']
        };
    });
}

function personaNames(): string[] {
    const raw = parse(readFileSync(join(ROOT, 'score/model/permission-sets.yaml'), 'utf8')) as {
        permissionSets: Record<string, { apiName: string }>;
    };
    return Object.values(raw.permissionSets).map((set) => set.apiName);
}

function main(): number {
    const { values } = parseArgs({ options: { base: { type: 'string' }, allow: { type: 'string' } } });
    if (values.base === undefined) {
        process.stderr.write('Give --base <git ref>, such as --base origin/main.\n');
        return 2;
    }
    const base = values.base;
    const baseFiles = new Set(git(['ls-tree', '-r', '--name-only', base]).split('\n'));
    const readBase: Reader = (path) => (baseFiles.has(path) ? git(['show', `${base}:${path}`]) : undefined);
    const readNow: Reader = (path) => {
        const full = join(ROOT, path);
        return existsSync(full) ? readFileSync(full, 'utf8') : undefined;
    };
    const nowFiles = new Set<string>();
    for (const root of PACKAGES) {
        const walk = (folder: string): void => {
            const full = join(ROOT, folder);
            if (!existsSync(full)) {
                return;
            }
            for (const entry of readdirSync(full, { withFileTypes: true })) {
                const path = `${folder}/${entry.name}`;
                if (entry.isDirectory()) {
                    walk(path);
                } else {
                    nowFiles.add(path);
                }
            }
        };
        walk(root);
    }
    for (const path of git(['ls-files']).split('\n')) {
        if (path.includes('/classes/')) {
            nowFiles.add(path);
        }
    }
    const allowed = values.allow === undefined ? undefined : readAllowed(values.allow);
    const used = new Set<string>();
    let unexplained = 0;
    for (const persona of personaNames()) {
        const before = accessOf(readBase, persona) ?? new Set<string>();
        const after = accessOf(readNow, persona) ?? new Set<string>();
        const sorted = { added: [] as string[], removed: [] as string[], new: [] as string[], gone: [] as string[] };
        for (const grant of after) {
            if (!before.has(grant)) {
                (subjectExists(grant, baseFiles) ? sorted.added : sorted.new).push(grant);
            }
        }
        for (const grant of before) {
            if (!after.has(grant)) {
                (subjectExists(grant, nowFiles) ? sorted.removed : sorted.gone).push(grant);
            }
        }
        process.stdout.write(
            `${persona}: ${before.size} grants before, ${after.size} after; ${sorted.added.length} added, ` +
                `${sorted.removed.length} removed, ${sorted.new.length} on new things, ${sorted.gone.length} on things that are gone\n`
        );
        for (const change of ['added', 'removed'] as const) {
            for (const grant of sorted[change].sort()) {
                const rule = allowed?.findIndex(
                    (item) => item.change === change && item.personas.includes(persona) && item.grants.includes(grant)
                );
                if (rule !== undefined && rule >= 0) {
                    used.add(`${rule}|${persona}|${grant}`);
                    process.stdout.write(`  ${change} ${grant} (listed)\n`);
                } else {
                    unexplained += allowed === undefined ? 0 : 1;
                    process.stdout.write(`  ${change} ${grant}${allowed === undefined ? '' : ' NOT LISTED'}\n`);
                }
            }
        }
    }
    let unused = 0;
    for (const [index, item] of (allowed ?? []).entries()) {
        for (const persona of item.personas) {
            for (const grant of item.grants) {
                if (!used.has(`${index}|${persona}|${grant}`)) {
                    unused += 1;
                    process.stdout.write(`listed but did not happen: ${item.change} ${grant} for ${persona}\n`);
                }
            }
        }
    }
    if (allowed !== undefined) {
        process.stdout.write(
            unexplained + unused === 0
                ? 'Access parity holds: every change is listed with its reason.\n'
                : `${unexplained} unlisted change(s), ${unused} listed change(s) that did not happen.\n`
        );
    }
    return unexplained + unused === 0 ? 0 : 1;
}

process.exitCode = main();
