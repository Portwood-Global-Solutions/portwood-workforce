#!/usr/bin/env node
// Lists every live service class that lacks an operation its generated contract interface declares (A41).
//
//   npm run contracts:gaps [-- <folder>]
//
// When the score adds an operation, or changes one's inputs, the regenerated PW_I<Part>Service gains a
// method the hand-written PW_<Part>Service does not have yet, so a fresh deploy of the combined code stops
// at that class. Run this on m1/integration before a fresh build: each line names the class and the
// missing method. A method inherited from a Portwood base class it extends counts. Exits 1 when anything
// is missing.

import { readFileSync, readdirSync, statSync } from 'node:fs';
import { basename, dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '../../..');
const INTERFACE = /^PW_I\w+Service$/;
const METHOD =
    /^\s*(?:(?:public|global|private|protected|static|virtual|override|abstract)\s+)*([\w<>,.\s]+?)\s+(\w+)\s*\(([^)]*)\)\s*[;{]/gm;
const KEYWORDS = new Set(['if', 'for', 'while', 'switch', 'catch', 'return', 'new', 'throw', 'else']);

export interface Gap {
    readonly service: string;
    readonly contract: string;
    readonly method: string;
}

function apexFiles(folder: string, found: Map<string, string> = new Map()): Map<string, string> {
    for (const name of readdirSync(folder)) {
        const path = join(folder, name);
        if (statSync(path).isDirectory()) {
            if (name !== 'node_modules') {
                apexFiles(path, found);
            }
        } else if (name.endsWith('.cls')) {
            found.set(basename(name, '.cls'), readFileSync(path, 'utf8'));
        }
    }
    return found;
}

function withoutComments(body: string): string {
    return body.replace(/\/\*[\s\S]*?\*\//g, '').replace(/\/\/.*$/gm, '');
}

/** Each method as name(type, type), types lower-cased, as Apex compares them. */
export function signatures(body: string): Set<string> {
    const result = new Set<string>();
    for (const match of withoutComments(body).matchAll(METHOD)) {
        const name = match[2] ?? '';
        if (KEYWORDS.has(name) || KEYWORDS.has((match[1] ?? '').trim())) {
            continue;
        }
        const types = (match[3] ?? '')
            .split(',')
            .map((param) =>
                param
                    .trim()
                    .replace(/\s+\w+$/, '')
                    .replace(/\s+/g, '')
                    .toLowerCase()
            )
            .filter((type) => type !== '');
        result.add(`${name}(${types.join(', ')})`);
    }
    return result;
}

const EXTENDS = /\bclass\s+\w+\s+extends\s+(PW_\w+)/;

/**
 * A class's methods and those it inherits from Portwood base classes it extends (PLT-017: a stand-in
 * base such as PW_ImportSheetsStandIns), following the chain once per class.
 */
export function inheritedSignatures(name: string, classes: ReadonlyMap<string, string>): Set<string> {
    const result = new Set<string>();
    const seen = new Set<string>();
    let current: string | undefined = name;
    while (current !== undefined && !seen.has(current) && classes.has(current)) {
        seen.add(current);
        const body = withoutComments(classes.get(current) ?? '');
        for (const method of signatures(body)) {
            result.add(method);
        }
        current = EXTENDS.exec(body)?.[1];
    }
    return result;
}

/** The gaps between each contract interface and the classes that implement it (stubs and tests aside). */
export function findGaps(classes: ReadonlyMap<string, string>): Gap[] {
    const gaps: Gap[] = [];
    for (const [contract, body] of classes) {
        if (!INTERFACE.test(contract)) {
            continue;
        }
        const wanted = signatures(body);
        const implementsIt = new RegExp(`\\bimplements\\b[^{]*\\b${contract}\\b`);
        for (const [service, serviceBody] of classes) {
            if (
                service.endsWith('Stub') ||
                service.endsWith('Test') ||
                !implementsIt.test(withoutComments(serviceBody))
            ) {
                continue;
            }
            const has = inheritedSignatures(service, classes);
            for (const method of wanted) {
                if (!has.has(method)) {
                    gaps.push({ service, contract, method });
                }
            }
        }
    }
    return gaps.sort((a, b) => `${a.service}${a.method}`.localeCompare(`${b.service}${b.method}`));
}

function main(): void {
    const folder = resolve(ROOT, process.argv[2] ?? 'force-app');
    const gaps = findGaps(apexFiles(folder));
    for (const gap of gaps) {
        console.log(`${gap.service} lacks ${gap.method} from ${gap.contract}`);
    }
    console.log(
        gaps.length === 0 ? 'Every live service has every operation its contract declares.' : `${gaps.length} missing.`
    );
    process.exitCode = gaps.length === 0 ? 0 : 1;
}

if (process.argv[1] !== undefined && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
    main();
}
