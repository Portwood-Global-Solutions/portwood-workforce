#!/usr/bin/env node
// Checks the service contracts in score/contracts and the Movement 1 task cards in score/tasks
// together, and lists every problem it finds.
//
//   node tools/generators/contracts/validate.ts
//
// Contracts: the rules in lib/rules.ts. Cards: the rules in lib/cardRules.ts (every card references
// real contracts, every operation is built by exactly one card, every file has one owner, the
// dependencies form no cycle, every card has a test plan with its regression scripts, and every
// user-facing card has a how-to article outline). Score: the rules in lib/score.ts (enums match the
// model's picklists, email templates are complete). It also checks the generated files are current.
// Exits 1 when anything fails.

import { existsSync, readFileSync, readdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { emitApex } from './lib/apex.ts';
import { BOARD_FILE, emitBoard } from './lib/board.ts';
import { checkCards } from './lib/cardRules.ts';
import { type ContractSet, hasAuraCaller, loadContracts } from './lib/model.ts';
import { checkContracts } from './lib/rules.ts';
import { checkScore } from './lib/score.ts';
import { type CardSet, loadCards, waves } from './lib/tasks.ts';
import { emitTypeScript } from './lib/typescript.ts';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', '..', '..');
const OBJECT_LINE = /^ {2}((?:PW_[A-Za-z0-9_]+__(?:c|e|mdt))|[A-Z][A-Za-z]+):\s*$/;

/** Warnings for object API names the contracts use that score/model does not define (yet). */
function modelWarnings(contracts: ContractSet): string[] {
    const dir = join(ROOT, 'score', 'model');
    if (!existsSync(dir)) {
        return [];
    }
    const defined = new Set<string>();
    for (const name of readdirSync(dir).filter((file) => file.endsWith('.yaml'))) {
        for (const line of readFileSync(join(dir, name), 'utf8').split('\n')) {
            const match = OBJECT_LINE.exec(line);
            if (match?.[1]) {
                defined.add(match[1]);
            }
        }
    }
    const warnings: string[] = [];
    for (const contract of contracts.contracts) {
        for (const [alias, api] of Object.entries(contract.objects)) {
            if (api.startsWith('PW_') && !defined.has(api)) {
                warnings.push(`${contract.file}: warning: ${alias} is ${api}, which score/model does not define`);
            }
        }
    }
    return warnings;
}

/**
 * Warnings for LWC cards that call an operation no LWC caller is marked on: the generator writes an
 * @AuraEnabled method only for operations with the lwc or flow caller (decision 0002), so the card
 * has nothing to import until the contract adds the caller.
 */
function auraWarnings(cards: CardSet, contracts: ContractSet): string[] {
    const warnings: string[] = [];
    for (const card of cards.cards.filter((item) => item.section === 'lwc')) {
        for (const key of card.consumes) {
            const op = contracts.operations.get(key);
            if (op && !hasAuraCaller(op)) {
                warnings.push(
                    `${card.file}: warning: ${card.id} (an LWC) calls ${key}, which has no lwc caller, so it ` +
                        'has no @AuraEnabled method; add lwc to its callers'
                );
            }
        }
    }
    return warnings;
}

function main(): number {
    const contracts = loadContracts(ROOT);
    const cards = loadCards(ROOT);
    const problems = [
        ...checkContracts(contracts),
        ...checkCards(cards, contracts, ROOT),
        ...checkScore(contracts.enums, new Set(contracts.operations.keys()), ROOT)
    ];
    if (problems.length === 0) {
        const files = new Map<string, string>([...emitApex(contracts), ...emitTypeScript(contracts)]);
        files.set(BOARD_FILE, emitBoard(cards, contracts));
        for (const [path, text] of files) {
            const full = join(ROOT, path);
            if (!existsSync(full) || readFileSync(full, 'utf8') !== text) {
                problems.push({ file: path, message: 'out of date; run node tools/generators/contracts/index.ts' });
            }
        }
    }
    for (const problem of problems) {
        process.stderr.write(`${problem.file}: ${problem.message}\n`);
    }
    for (const warning of [...modelWarnings(contracts), ...auraWarnings(cards, contracts)]) {
        process.stdout.write(`${warning}\n`);
    }
    const wave = waves(cards);
    const waveCount = Math.max(0, ...[...wave.values()].filter((value) => Number.isFinite(value)));
    const modules = new Set(cards.cards.map((card) => card.module));
    const ops = contracts.operations.size;
    process.stdout.write(
        `${contracts.contracts.length} contracts, ${ops} operations; ${cards.cards.length} task cards in ` +
            `${modules.size} modules, ${waveCount} dependency waves. ` +
            (problems.length === 0 ? 'No problems.\n' : `${problems.length} problems.\n`)
    );
    return problems.length === 0 ? 0 : 1;
}

process.exitCode = main();
