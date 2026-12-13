// The rules every Movement 1 task card must meet, checked against the contracts: ids, references,
// one owner per file, a dependency graph without cycles, test plans with regression scripts, article
// outlines for user-facing cards, the size budget, and the merge order of a delivery slice.

import { existsSync, readdirSync } from 'node:fs';
import { join } from 'node:path';
import { CORE_DIR, PORTAL_DIR } from './apex.ts';
import { BOARD_FILE } from './board.ts';
import { type ContractSet, type Operation, type Problem, hasAuraCaller } from './model.ts';
import { type Card, type CardSet, SLICE_PLANS, TASK_DIR, implementers, mergesAfter, waves } from './tasks.ts';
import { BUNDLES, SHARED_DIR } from './typescript.ts';

export const SECTIONS = ['service', 'screen', 'portal', 'lwc', 'report', 'data', 'platform', 'catchup'];
export const AUDIENCES = ['coordinator', 'lead', 'admin', 'volunteer', 'group-leader', 'contributor'];
const EFFORTS = ['high', 'xhigh'];
const USER_FACING_SECTIONS = ['screen', 'portal', 'lwc', 'report'];
const SERVICE_SECTIONS = ['service', 'data'];
const STATUSES = ['todo', 'doing', 'done'];
const CARD_ID = /^([A-Z][A-Z0-9]*)-(\d{3})$/;
const SLUG = /^[a-z0-9]+(?:-[a-z0-9]+)*$/;
const MODULE = /^[a-z][a-z0-9]*(?:-[a-z0-9]+)*$/;
const LINK_PREFIXES = ['{{org}}/', '{{site}}/'];
const CI_ATTEMPTS = 3;
const MAX_CHANGED_LINES = 400;

/** Paths only generators write; no card may own them. */
const GENERATED_PATHS = [
    `${CORE_DIR}/`,
    `${PORTAL_DIR}/`,
    `${SHARED_DIR}/`,
    ...BUNDLES.flatMap((bundle) => [`${bundle.apiDir}/generated/`, `${bundle.apiDir}/mocks/`]),
    BOARD_FILE,
    'score/contracts/',
    `${TASK_DIR}/`
];

function isDir(path: string): boolean {
    return path.endsWith('/');
}

/** True when `a` and `b` name the same file, or one is a folder holding the other. */
function overlaps(a: string, b: string): boolean {
    if (a === b) {
        return true;
    }
    return (isDir(a) && b.startsWith(a)) || (isDir(b) && a.startsWith(b));
}

/** Every path a card owns: its files and test files, with the -meta.xml twin of each Apex class. */
export function ownedPaths(card: Card): string[] {
    const paths = [...card.files, ...card.test_files];
    for (const path of [...paths]) {
        if (path.endsWith('.cls')) {
            paths.push(`${path}-meta.xml`);
        }
    }
    return paths;
}

function checkPath(path: string, add: (message: string) => void): void {
    if (
        path.startsWith('/') ||
        path.includes('..') ||
        path.includes('\\') ||
        /^[A-Za-z]:/.test(path) ||
        path.includes('~')
    ) {
        add(`path ${path} must be repo-relative`);
    }
    if (/\s/.test(path)) {
        add(`path ${path} must not contain spaces`);
    }
}

function opsOf(keys: string[], contracts: ContractSet, add: (message: string) => void, what: string): Operation[] {
    const found: Operation[] = [];
    for (const key of keys) {
        const op = contracts.operations.get(key);
        if (op) {
            found.push(op);
        } else {
            add(`${what} ${key} is not an operation in score/contracts`);
        }
    }
    return found;
}

/** The folder a card's regression scripts and feature file use: the module, or an example card's file name. */
export function cardFolder(card: Card): string {
    return card.example ? card.folder : card.module.toLowerCase();
}

function checkRegression(card: Card, add: (message: string) => void): void {
    const lower = cardFolder(card);
    const { ui, api } = card.test_plan.regression;
    const needsUi = USER_FACING_SECTIONS.includes(card.section) && !card.example;
    if (card.example || card.section === 'platform') {
        if (!api && !ui) {
            add(
                `${card.example ? 'an example' : 'a platform'} card names at least one regression script (test_plan.regression.ui or .api)`
            );
        }
    } else if (!api) {
        add('test_plan.regression.api is required: every card has an API regression script');
    }
    if (api && api !== `tests/regression/api/${lower}/${card.id}.spec.ts`) {
        add(`test_plan.regression.api should be tests/regression/api/${lower}/${card.id}.spec.ts`);
    }
    if (needsUi && !ui) {
        add('test_plan.regression.ui is required: a card with screens has a Playwright regression script');
    }
    if (ui && ui !== `tests/regression/ui/${lower}/${card.id}.spec.ts`) {
        add(`test_plan.regression.ui should be tests/regression/ui/${lower}/${card.id}.spec.ts`);
    }
    for (const path of [ui, api]) {
        if (path && !card.test_files.includes(path)) {
            add(`regression script ${path} must be listed in test_files (it is written before the code)`);
        }
    }
}

function checkTestPlan(card: Card, ops: Operation[], add: (message: string) => void): void {
    const plan = card.test_plan;
    if (plan.unit.length === 0) {
        add('test_plan.unit needs at least one case');
    }
    if (plan.negative.length === 0) {
        add('test_plan.negative needs at least one case');
    }
    if (SERVICE_SECTIONS.includes(card.section) && !card.example && plan.bulk.length === 0) {
        add('test_plan.bulk needs a 200-record case for a service card');
    }
    const signedIn = ops.some((op) => op.audience === 'portal');
    const guestFacing = signedIn || ops.some((op) => op.audience === 'public');
    if (
        (SERVICE_SECTIONS.includes(card.section) || card.section === 'portal') &&
        guestFacing &&
        plan.guest.length === 0
    ) {
        add('test_plan.guest needs cases: this card serves portal or public operations');
    }
    checkRegression(card, add);
}

function checkArticle(
    card: Card,
    slugs: Map<string, string>,
    existing: Set<string>,
    add: (message: string) => void
): void {
    if (card.example) {
        // An example card registers a Movement 0 feature for the regression harness; its article,
        // if any, belongs to the track that built the feature.
        return;
    }
    const article = card.article;
    const userFacing = card.user_facing || card.screens.length > 0;
    if (USER_FACING_SECTIONS.includes(card.section) && !userFacing) {
        add(`a ${card.section} card is user-facing: set user_facing: true or list its screens`);
    }
    if (!userFacing) {
        return;
    }
    if (!article) {
        add('a user-facing card needs an article outline (article: { slug, title, audience, ... })');
        return;
    }
    if (!SLUG.test(article.slug)) {
        add(`article slug ${article.slug} must be lowercase words joined by dashes`);
    }
    if (!article.title) {
        add('article.title is required');
    }
    if (!AUDIENCES.includes(article.audience)) {
        add(`article.audience must be one of ${AUDIENCES.join(', ')}`);
    }
    if (!MODULE.test(article.module)) {
        add('article.module must be lowercase words joined by dashes');
    }
    for (const slug of article.prerequisites) {
        if (!slugs.has(slug) && !existing.has(slug)) {
            add(`article prerequisite ${slug} is neither a card article nor an article in docs/how-to`);
        }
    }
    if (article.next === article.slug) {
        add('article.next cannot be the article itself');
    } else if (article.next !== 'index' && !slugs.has(article.next) && !existing.has(article.next)) {
        add(`article.next ${article.next || '(empty)'} must be "index" or another article slug`);
    }
    if (article.steps.length === 0) {
        add('article.steps needs at least one step');
    }
    article.steps.forEach((step, index) => {
        const where = `article step ${index + 1}`;
        if (!step.do || !step.screen || !step.link) {
            add(`${where} needs do, screen (what its screenshot shows), and link`);
        }
        if (step.link && !LINK_PREFIXES.some((prefix) => step.link.startsWith(prefix))) {
            add(`${where} link must start with {{org}}/ or {{site}}/`);
        }
        if (step.link && step.link.includes('PW_Console') && !step.link.startsWith('{{org}}/app/c__PW_Console#/')) {
            add(`${where} Console link must look like {{org}}/app/c__PW_Console#/<route>`);
        }
    });
    if (!card.files.includes(`docs/how-to/${article.slug}.md`)) {
        add(`files must include docs/how-to/${article.slug}.md`);
    }
    if (!card.test_files.includes(`tests/journeys/docs/${article.slug}.docs.ts`)) {
        add(`test_files must include tests/journeys/docs/${article.slug}.docs.ts, the article's screenshot capture`);
    }
}

/**
 * A slice runs ahead of its wave, so its merge order must hold on its own: every card a slice card
 * waits for (mergesAfter) is done, or is in the same slice with a lower priority.
 */
/**
 * True when one of two cards is done and the other is not: a finished card's files pass to the card that
 * changes them next. Changes to those files still pick the done card's regression scripts
 * (scripts/ci/changed-cards.ts), so its working feature stays checked.
 */
function handedOn(cards: CardSet, a: string, b: string): boolean {
    const done = (id: string): boolean => cards.byId.get(id)?.status === 'done';
    return done(a) !== done(b);
}

/**
 * True when one card may change the files the other owns: a catch-up card and a card it covers, or a
 * follow-up card and the earlier card it follows (and so depends on).
 */
function sharesFiles(cards: CardSet, a: string, b: string): boolean {
    const first = cards.byId.get(a);
    const second = cards.byId.get(b);
    return Boolean(
        first?.covers.includes(b) ||
        second?.covers.includes(a) ||
        first?.follows.includes(b) ||
        second?.follows.includes(a)
    );
}

/** A follow-up card changes the files of earlier cards it depends on, after they merge. */
function checkFollows(card: Card, cards: CardSet, add: (message: string) => void): void {
    for (const id of card.follows) {
        const other = cards.byId.get(id);
        if (!other) {
            add(`follows ${id}, which is not a task card`);
        } else if (id === card.id) {
            add('a card cannot follow itself');
        } else if (other.section === 'catchup') {
            add(`follows ${id}, a catch-up card; follow the card that owns the files`);
        } else if (!card.depends_on.includes(id)) {
            add(`follows ${id}, so depends_on must list ${id}`);
        }
    }
}

/**
 * A catch-up card does the work the fast lane deferred for the cards it covers: the separately written
 * tests, the how-to article, the regression scripts, and the red team pass. It implements nothing,
 * waits for every card it covers, and needs no scenarios or regression script of its own.
 */
function checkCatchUp(card: Card, cards: CardSet, add: (message: string) => void): void {
    if (card.implements.length > 0 || card.consumes.length > 0) {
        add('a catch-up card implements and consumes no operation');
    }
    if (card.user_facing || card.article) {
        add('a catch-up card has no article of its own; it writes the articles of the cards it covers');
    }
    if (card.test_plan.unit.length === 0) {
        add('test_plan.unit lists what the catch-up checks before it is done');
    }
    for (const id of card.covers) {
        const covered = cards.byId.get(id);
        if (!covered) {
            add(`covers ${id}, which is not a card`);
            continue;
        }
        if (covered.section === 'catchup' || covered.example) {
            add(`covers ${id}, which is a catch-up or example card`);
        }
        if (!card.depends_on.includes(id)) {
            add(`covers ${id}, so it must depend on it`);
        }
    }
}

/** While any catch-up card exists, every Movement 1 card not yet done is covered by exactly one. */
function checkCoverage(cards: CardSet): Problem[] {
    const problems: Problem[] = [];
    const catchUps = cards.cards.filter((card) => card.section === 'catchup');
    if (catchUps.length === 0) {
        return problems;
    }
    const coveredBy = new Map<string, string[]>();
    for (const catchUp of catchUps) {
        for (const id of catchUp.covers) {
            coveredBy.set(id, [...(coveredBy.get(id) ?? []), catchUp.id]);
        }
    }
    for (const card of cards.cards) {
        if (card.example || card.section === 'catchup' || card.status === 'done') {
            continue;
        }
        const by = coveredBy.get(card.id) ?? [];
        if (by.length !== 1) {
            problems.push({
                file: card.file,
                message: `${card.id}: covered by ${by.length === 0 ? 'no catch-up card' : by.join(' and ')}; the fast lane needs exactly one`
            });
        }
    }
    return problems;
}

function checkSlices(cards: CardSet): Problem[] {
    const problems: Problem[] = [];
    const builtBy = implementers(cards);
    for (const card of cards.cards) {
        const add = (message: string): void => {
            problems.push({ file: card.file, message: `${card.id}: ${message}` });
        };
        if (card.slice === undefined) {
            if (card.priority !== undefined) {
                add('priority orders the cards of a slice; set slice too');
            }
            continue;
        }
        if (!Object.hasOwn(SLICE_PLANS, card.slice)) {
            add(`slice must be one of ${Object.keys(SLICE_PLANS).join(', ')}`);
            continue;
        }
        const priority = card.priority;
        if (priority === undefined || !Number.isInteger(priority) || priority < 1) {
            add('priority must be a whole number from 1 (its merge round in the slice)');
            continue;
        }
        for (const id of mergesAfter(card, builtBy)) {
            const other = cards.byId.get(id);
            if (!other || other.status === 'done') {
                continue;
            }
            if (other.slice !== card.slice) {
                add(`it merges after ${id}, so ${id} must be done or in slice ${card.slice}`);
            } else if (other.priority === undefined || other.priority >= priority) {
                add(`it merges after ${id}, so ${id} needs a priority below ${priority}`);
            }
        }
    }
    return problems;
}

/** Every rule for every card. Empty when the cards are ready for Movement 1. */
export function checkCards(cards: CardSet, contracts: ContractSet, root: string): Problem[] {
    const problems: Problem[] = [...cards.problems];
    const slugs = new Map<string, string>();
    for (const card of cards.cards) {
        if (card.article?.slug) {
            if (slugs.has(card.article.slug)) {
                problems.push({
                    file: card.file,
                    message: `${card.id}: article slug ${card.article.slug} is also used by ${slugs.get(card.article.slug)}`
                });
            }
            slugs.set(card.article.slug, card.id);
        }
    }
    const howTo = join(root, 'docs', 'how-to');
    const existing = new Set(
        existsSync(howTo)
            ? readdirSync(howTo)
                  .filter((name) => name.endsWith('.md'))
                  .map((name) => name.replace(/\.md$/, ''))
            : []
    );
    const implementer = new Map<string, string>();
    const owners: { path: string; id: string }[] = [];
    const scenarios = new Map<string, string>();

    for (const card of cards.cards) {
        const add = (message: string): void => {
            problems.push({ file: card.file, message: `${card.id || '(no id)'}: ${message}` });
        };
        const match = CARD_ID.exec(card.id);
        if (!match) {
            add('id must look like HRS-001 (module prefix, dash, three digits)');
        } else if (match[1] !== card.module) {
            add(`id prefix ${match[1]} must match the module ${card.module}`);
        } else if (card.example !== (match[2] === '000')) {
            add(
                card.example
                    ? 'an example card (example: true) is numbered 000, for example CON-000'
                    : 'number 000 is kept for Movement 0 example cards (example: true)'
            );
        }
        if (!card.title) {
            add('title is required');
        }
        if (!card.goal) {
            add('goal is required');
        }
        if (!STATUSES.includes(card.status)) {
            add(`status must be one of ${STATUSES.join(', ')}`);
        }
        if (!SECTIONS.includes(card.section)) {
            add(`section must be one of ${SECTIONS.join(', ')}`);
        }
        if (!EFFORTS.includes(card.effort)) {
            add(`effort must be one of ${EFFORTS.join(', ')}`);
        }
        if (card.score_slices.length === 0) {
            add('score_slices needs at least one slice of the score');
        }
        for (const slice of card.score_slices) {
            const file = slice.split('#')[0] ?? '';
            if (file.startsWith('score/contracts/') && !existsSync(join(root, file))) {
                add(`score slice ${slice} names a contract file that does not exist`);
            }
        }

        const implemented = opsOf(card.implements, contracts, add, 'implements');
        const consumed = opsOf(card.consumes, contracts, add, 'consumes');
        for (const op of implemented) {
            const other = implementer.get(op.key);
            if (other) {
                add(`${op.key} is already implemented by ${other}`);
            }
            implementer.set(op.key, card.id);
        }
        if (card.example && implemented.length > 0) {
            add('an example card implements no operation; Movement 1 cards build them');
        }
        if (card.example && card.depends_on.length > 0) {
            add('an example card depends on no card: it registers a feature that already works');
        }
        // A follow-up service card changes operations the card it follows implements.
        if (
            SERVICE_SECTIONS.includes(card.section) &&
            !card.example &&
            implemented.length === 0 &&
            card.follows.length === 0
        ) {
            add('a service card implements at least one operation, or follows the card that does');
        }
        if (!SERVICE_SECTIONS.includes(card.section) && implemented.length > 0) {
            add('only service and data cards implement operations; screens consume them');
        }
        for (const op of consumed) {
            if (card.section === 'screen' && op.audience !== 'staff') {
                add(`${op.key} is a ${op.audience} operation; Console screens call staff operations`);
            }
            if (card.section === 'lwc' && op.audience !== 'staff' && !hasAuraCaller(op)) {
                add(`${op.key} is a ${op.audience} operation; LWCs call staff operations or ones with the lwc caller`);
            }
            if (card.section === 'portal' && op.audience !== 'portal' && op.audience !== 'public') {
                add(`${op.key} is a ${op.audience} operation; portal pages call portal and public operations`);
            }
        }

        const catchUp = card.section === 'catchup';
        if (card.files.length === 0 && !catchUp) {
            add('files needs at least one path the card may change');
        }
        for (const path of [...card.files, ...card.test_files, ...card.read_only]) {
            checkPath(path, add);
        }
        for (const path of ownedPaths(card)) {
            const generated = GENERATED_PATHS.find((item) => overlaps(item, path));
            if (generated) {
                add(`${path} is generator output (${generated}); no card may own it`);
            }
            for (const owner of owners) {
                if (
                    owner.id !== card.id &&
                    !sharesFiles(cards, owner.id, card.id) &&
                    !handedOn(cards, owner.id, card.id) &&
                    overlaps(owner.path, path)
                ) {
                    add(`${path} is also owned by ${owner.id} (${owner.path})`);
                }
            }
        }
        for (const path of ownedPaths(card)) {
            owners.push({ path, id: card.id });
        }
        for (const path of card.read_only) {
            if (card.files.some((own) => overlaps(own, path))) {
                add(`${path} is both read-only and owned by this card`);
            }
        }

        for (const dep of card.depends_on) {
            if (dep === card.id) {
                add('a card cannot depend on itself');
            } else if (!cards.byId.has(dep)) {
                add(`depends on ${dep}, which is not a card`);
            }
        }

        const feature = `score/acceptance/${cardFolder(card)}.feature`;
        if (card.acceptance.feature !== feature) {
            add(`acceptance.feature should be ${feature}`);
        }
        if (card.acceptance.scenarios.length === 0 && !catchUp) {
            add('acceptance.scenarios needs at least one scenario name');
        }
        for (const scenario of card.acceptance.scenarios) {
            const key = `${card.acceptance.feature}\u0000${scenario.toLowerCase()}`;
            const other = scenarios.get(key);
            if (other && other !== card.id) {
                add(`scenario "${scenario}" is also named by ${other} in ${card.acceptance.feature}`);
            }
            scenarios.set(key, card.id);
        }

        if (catchUp) {
            checkCatchUp(card, cards, add);
        } else {
            checkTestPlan(card, [...implemented, ...consumed], add);
            checkArticle(card, slugs, existing, add);
            checkFollows(card, cards, add);
            if (card.covers.length > 0) {
                add('only a catch-up card (section: catchup) covers other cards');
            }
        }
        if (catchUp && card.follows.length > 0) {
            add('a catch-up card covers cards; it follows none');
        }

        if (card.budget.ci_attempts !== CI_ATTEMPTS) {
            add(`budget.ci_attempts must be ${CI_ATTEMPTS}`);
        }
        const maxLines = MAX_CHANGED_LINES * Math.max(1, card.covers.length);
        if (!(card.budget.changed_lines > 0 && card.budget.changed_lines <= maxLines)) {
            add(`budget.changed_lines must be between 1 and ${maxLines}`);
        }
    }

    for (const op of contracts.operations.values()) {
        if (cards.cards.length > 0 && !implementer.has(op.key)) {
            problems.push({ file: TASK_DIR, message: `${op.key} is not implemented by any card` });
        }
    }
    problems.push(...checkSlices(cards));
    problems.push(...checkCoverage(cards));
    const wave = waves(cards);
    for (const card of cards.cards) {
        if (!Number.isFinite(wave.get(card.id))) {
            problems.push({
                file: card.file,
                message: `${card.id}: its dependencies form a cycle or name a missing card`
            });
        }
    }
    return problems;
}
