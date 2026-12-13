#!/usr/bin/env node
// Lists the task cards a change touches, so CI runs only their regression scripts.
//
//   node scripts/ci/changed-cards.ts --base <git ref> [--head <ref>] [--github-output]
//   node scripts/ci/changed-cards.ts --files <file> [<file> ...]   (for local checks)
//
// A card is touched when a changed file matches one of its owned files, or when one of its
// regression scripts changed (tests/regression/{ui,api}/<module>/<CARD-ID>.spec.ts).
//
// Task cards are score/tasks/*.yaml. Each file holds one card, or a list of cards under
// `cards:`. A card gives its ID as `id` and its owned files (repo-relative paths or globs
// with `*`, `**`, `?`; a folder path covers everything in it) as `files` and `test_files`
// (score/tasks/README.md). The names `owns`, `owned_files`, `ownedFiles`, and `files.owned`
// are read too.
//
// Prints one card ID per line. With --github-output it also writes `cards` (a JSON array)
// and `count` to $GITHUB_OUTPUT.

import { appendFileSync, existsSync, readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';
import { parse } from 'yaml';
import { REPO_ROOT, changedFiles, fail, globToRegExp, readArgs, stringArg } from '../lib/common.ts';

const TASKS_DIR = join(REPO_ROOT, 'score', 'tasks');
const REGRESSION_SCRIPT = /^tests\/regression\/(?:ui|api)\/[^/]+\/([^/]+)\.spec\.ts$/;

export interface Card {
    id: string;
    owns: string[];
    source: string;
}

type RawCard = Record<string, unknown>;

function asStrings(value: unknown): string[] {
    return Array.isArray(value) ? value.filter((item): item is string => typeof item === 'string') : [];
}

function readCard(raw: RawCard, source: string): Card | null {
    const id = raw.id ?? raw.card ?? raw.cardId;
    if (typeof id !== 'string' || id.trim() === '') {
        return null;
    }
    const files = raw.files as RawCard | string[] | undefined;
    const owns = [
        ...asStrings(raw.files),
        ...asStrings(raw.test_files),
        ...asStrings(raw.owns),
        ...asStrings(raw.owned_files),
        ...asStrings(raw.ownedFiles),
        ...asStrings(files && !Array.isArray(files) ? files.owned : undefined)
    ];
    return { id: id.trim(), owns, source };
}

export function loadCards(folder = TASKS_DIR): Card[] {
    if (!existsSync(folder)) {
        return [];
    }
    const cards: Card[] = [];
    for (const name of readdirSync(folder)
        .filter((file) => /\.ya?ml$/.test(file))
        .sort()) {
        const source = `score/tasks/${name}`;
        const document = parse(readFileSync(join(folder, name), 'utf8')) as RawCard | RawCard[] | null;
        const raws = Array.isArray(document)
            ? document
            : Array.isArray(document?.cards)
              ? (document.cards as RawCard[])
              : document
                ? [document]
                : [];
        for (const raw of raws) {
            const card = readCard(raw, source);
            if (card) {
                cards.push(card);
            }
        }
    }
    return cards;
}

export function ownsFile(owned: string, file: string): boolean {
    if (/[*?]/.test(owned)) {
        return globToRegExp(owned).test(file);
    }
    const folder = owned.endsWith('/') ? owned : `${owned}/`;
    return file === owned || file.startsWith(folder);
}

export function touchedCards(cards: Card[], files: string[]): string[] {
    const touched = new Set<string>();
    for (const file of files) {
        const script = REGRESSION_SCRIPT.exec(file);
        if (script) {
            touched.add(script[1]);
        }
        for (const card of cards) {
            if (card.owns.some((owned) => ownsFile(owned, file))) {
                touched.add(card.id);
            }
        }
    }
    return [...touched].sort();
}

function main(argv: string[]): number {
    const args = readArgs(argv);
    const filesIndex = argv.indexOf('--files');
    let files: string[];
    if (filesIndex >= 0) {
        files = argv.slice(filesIndex + 1).filter((value) => !value.startsWith('--'));
    } else {
        const base =
            stringArg(args, 'base') ?? fail('Usage: node scripts/ci/changed-cards.ts --base <ref> [--head <ref>]');
        files = changedFiles(base, stringArg(args, 'head', 'HEAD'));
    }
    const cards = touchedCards(loadCards(), files);
    if (cards.length > 0) {
        process.stdout.write(`${cards.join('\n')}\n`);
    }
    if (args['github-output'] && process.env.GITHUB_OUTPUT) {
        appendFileSync(process.env.GITHUB_OUTPUT, `cards=${JSON.stringify(cards)}\ncount=${cards.length}\n`);
    }
    process.stderr.write(`${cards.length} card(s) touched by ${files.length} changed file(s).\n`);
    return 0;
}

if (process.argv[1]?.endsWith('changed-cards.ts')) {
    process.exitCode = main(process.argv.slice(2));
}
