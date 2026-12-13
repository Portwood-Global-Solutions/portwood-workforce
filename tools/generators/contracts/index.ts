#!/usr/bin/env node
// Generates code from the service contracts in score/contracts and the task board from score/tasks.
//
//   node tools/generators/contracts/index.ts           write every generated file
//   node tools/generators/contracts/index.ts --check   change nothing; exit 1 if any file drifts
//
// Writes Apex interfaces, DTOs, stubs, the Console and portal REST resources, the Aura controllers
// LWCs and Flow screens call, and contract tests; the permission fragment that grants their classes
// (score/permissions/contracts.yaml); the shared contract types, and the typed client, transport,
// mocks, and fixtures for the Console and the portal; and docs/build/task-board.md.
// Runs with plain `node` (Node 22.18 or later strips the types). Output is deterministic.

import { readdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { CORE_DIR, PORTAL_DIR, emitApex } from './lib/apex.ts';
import { BOARD_FILE, emitBoard } from './lib/board.ts';
import { loadContracts } from './lib/model.ts';
import { sync } from './lib/output.ts';
import { PERMISSION_FRAGMENT_FILE, emitPermissionFragment } from './lib/permissions.ts';
import { checkContracts } from './lib/rules.ts';
import { loadCards } from './lib/tasks.ts';
import { BUNDLES, SHARED_DIR, emitTypeScript } from './lib/typescript.ts';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', '..', '..');

/** The names of every Apex class under force-app, so a grant is written only for a class that exists. */
function apexClassNames(): Set<string> {
    const names = new Set<string>();
    for (const entry of readdirSync(join(ROOT, 'force-app'), { recursive: true, withFileTypes: true })) {
        if (entry.isFile() && entry.name.endsWith('.cls')) {
            names.add(entry.name.slice(0, -'.cls'.length));
        }
    }
    return names;
}

function main(): number {
    const check = process.argv.includes('--check');
    const contracts = loadContracts(ROOT);
    const problems = checkContracts(contracts);
    if (problems.length > 0) {
        for (const problem of problems) {
            process.stderr.write(`${problem.file}: ${problem.message}\n`);
        }
        process.stderr.write('The contracts have problems; run validate.ts for the full list.\n');
        return 1;
    }
    const cards = loadCards(ROOT);
    const files = new Map<string, string>([...emitApex(contracts), ...emitTypeScript(contracts)]);
    files.set(BOARD_FILE, emitBoard(cards, contracts));
    const classes = apexClassNames();
    files.set(
        PERMISSION_FRAGMENT_FILE,
        emitPermissionFragment(contracts, (name) => classes.has(name))
    );
    const owned = [
        CORE_DIR,
        PORTAL_DIR,
        SHARED_DIR,
        ...BUNDLES.flatMap((bundle) => [`${bundle.apiDir}/generated`, `${bundle.apiDir}/mocks`])
    ];
    // The model generator (tools/generators/model) writes the record types beside the client.
    const othersOwn = new Set(BUNDLES.map((bundle) => `${bundle.apiDir}/generated/records.ts`));
    const result = sync(ROOT, files, owned, check, othersOwn);
    const verb = check ? 'out of date' : 'written';
    for (const path of result.written) {
        process.stdout.write(`${verb}: ${path}\n`);
    }
    for (const path of result.removed) {
        process.stdout.write(`${check ? 'stale' : 'removed'}: ${path}\n`);
    }
    const drift = result.written.length + result.removed.length;
    process.stdout.write(
        `${contracts.contracts.length} contracts, ${contracts.operations.size} operations, ${files.size} files ` +
            `(${result.unchanged} unchanged, ${result.written.length} ${verb}, ${result.removed.length} ` +
            `${check ? 'stale' : 'removed'}).\n`
    );
    if (check && drift > 0) {
        process.stderr.write('Generated files drifted from the score. Run: node tools/generators/contracts/index.ts\n');
        return 1;
    }
    return 0;
}

process.exitCode = main();
