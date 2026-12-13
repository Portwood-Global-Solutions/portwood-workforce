// Loads the Movement 1 task cards in score/tasks/*.yaml and works out their dependency waves.

import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { parse } from 'yaml';
import type { Problem } from './model.ts';

export const TASK_DIR = join('score', 'tasks');

export interface ArticleStep {
    do: string;
    screen: string;
    link: string;
}

export interface ArticleOutline {
    slug: string;
    title: string;
    audience: string;
    module: string;
    prerequisites: string[];
    next: string;
    steps: ArticleStep[];
}

export interface TestPlan {
    unit: string[];
    bulk: string[];
    negative: string[];
    guest: string[];
    blue_button: string[];
    regression: { ui?: string; api?: string };
}

export interface Card {
    id: string;
    file: string;
    module: string;
    /**
     * A Movement 0 example card (`example: true`, id `<MODULE>-000`): a feature that already works,
     * registered so the regression harness has a real UI flow and API script to run. Example cards
     * build no operation, need no article, and are left off the Movement 1 task board.
     */
    example: boolean;
    /** The card's folder under tests/regression/{ui,api}/ and score/acceptance: its card file's name. */
    folder: string;
    /** Where the card stands: todo (the default), doing, or done. A done card's regression scripts hold no fixme. */
    status: string;
    title: string;
    section: string;
    effort: string;
    user_facing: boolean;
    screens: string[];
    goal: string;
    score_slices: string[];
    implements: string[];
    consumes: string[];
    files: string[];
    test_files: string[];
    read_only: string[];
    depends_on: string[];
    acceptance: { feature: string; scenarios: string[] };
    test_plan: TestPlan;
    article?: ArticleOutline;
    budget: { ci_attempts: number; changed_lines: number };
    /**
     * The delivery slice the card belongs to (`slice: first`), when the conductor runs a set of cards
     * ahead of the rest of its wave. See SLICE_PLANS.
     */
    slice?: string;
    /** The card's merge round inside its slice: 1 merges first. Required when `slice` is set. */
    priority?: number;
    /**
     * A catch-up card (`section: catchup`) lists the cards of its module whose deferred work it does:
     * the separately written tests, the how-to article, the regression scripts, and the red team pass
     * that the fast lane put off (docs/build/m1-first-slice.md). It may change the files those cards own.
     */
    covers: string[];
    /**
     * A follow-up card names the earlier card whose files it changes once that card has merged, such as
     * a step added to a wizard another card built. It depends on that card, so the two never change the
     * files at the same time.
     */
    follows: string[];
}

/** Each delivery slice and the build doc that plans it. */
export const SLICE_PLANS: Record<string, string> = {
    first: 'docs/build/m1-first-slice.md'
};

export interface CardSet {
    cards: Card[];
    byId: Map<string, Card>;
    problems: Problem[];
}

type Raw = Record<string, unknown>;

function record(value: unknown): Raw {
    return typeof value === 'object' && value !== null && !Array.isArray(value) ? (value as Raw) : {};
}

function strings(value: unknown): string[] {
    if (Array.isArray(value)) {
        return value.map((item) => String(item));
    }
    return typeof value === 'string' && value ? [value] : [];
}

function str(value: unknown): string {
    return typeof value === 'string' ? value : '';
}

function parseArticle(value: unknown): ArticleOutline | undefined {
    if (typeof value === 'string') {
        return { slug: value, title: '', audience: '', module: '', prerequisites: [], next: '', steps: [] };
    }
    const body = record(value);
    if (!body.slug) {
        return undefined;
    }
    const steps = Array.isArray(body.steps) ? body.steps : [];
    return {
        slug: str(body.slug),
        title: str(body.title),
        audience: str(body.audience),
        module: str(body.module),
        prerequisites: strings(body.prerequisites),
        next: str(body.next),
        steps: steps.map((step) => {
            const item = record(step);
            return { do: str(item.do), screen: str(item.screen), link: str(item.link) };
        })
    };
}

function parseCard(raw: Raw, file: string, module: string): Card {
    const plan = record(raw.test_plan);
    const regression = record(plan.regression);
    const acceptance = record(raw.acceptance);
    const budget = record(raw.budget);
    const card: Card = {
        id: str(raw.id),
        file,
        module: str(raw.module) || module,
        example: raw.example === true,
        folder: file.replace(/^.*\//, '').replace(/\.yaml$/, ''),
        status: str(raw.status) || 'todo',
        title: str(raw.title),
        section: str(raw.section),
        effort: str(raw.effort),
        user_facing: raw.user_facing === true,
        screens: strings(raw.screens),
        goal: str(raw.goal),
        score_slices: strings(raw.score_slices),
        implements: strings(raw.implements),
        consumes: strings(raw.consumes),
        files: strings(raw.files),
        test_files: strings(raw.test_files),
        read_only: strings(raw.read_only),
        depends_on: strings(raw.depends_on),
        acceptance: { feature: str(acceptance.feature), scenarios: strings(acceptance.scenarios) },
        test_plan: {
            unit: strings(plan.unit),
            bulk: strings(plan.bulk),
            negative: strings(plan.negative),
            guest: strings(plan.guest),
            blue_button: strings(plan.blue_button),
            regression: {}
        },
        budget: { ci_attempts: Number(budget.ci_attempts ?? 0), changed_lines: Number(budget.changed_lines ?? 0) },
        covers: strings(raw.covers),
        follows: strings(raw.follows)
    };
    if (typeof regression.ui === 'string') {
        card.test_plan.regression.ui = regression.ui;
    }
    if (typeof regression.api === 'string') {
        card.test_plan.regression.api = regression.api;
    }
    const article = parseArticle(raw.article);
    if (article) {
        card.article = article;
    }
    if (raw.slice !== undefined) {
        card.slice = str(raw.slice);
    }
    if (raw.priority !== undefined) {
        card.priority = Number(raw.priority);
    }
    return card;
}

/** Reads every task card. A file holds `{ module, cards: [...] }`, a list of cards, or one card. */
export function loadCards(root: string): CardSet {
    const dir = join(root, TASK_DIR);
    const set: CardSet = { cards: [], byId: new Map(), problems: [] };
    if (!existsSync(dir)) {
        return set;
    }
    const names = readdirSync(dir)
        .filter((name) => name.endsWith('.yaml'))
        .sort();
    for (const name of names) {
        const file = `score/tasks/${name}`;
        let doc: unknown;
        try {
            doc = parse(readFileSync(join(dir, name), 'utf8'));
        } catch (error) {
            set.problems.push({ file, message: `YAML does not parse: ${(error as Error).message}` });
            continue;
        }
        const body = record(doc);
        const module = str(body.module);
        let raws: unknown[] = [];
        if (Array.isArray(doc)) {
            raws = doc;
        } else if (Array.isArray(body.cards)) {
            raws = body.cards;
        } else if (body.id) {
            raws = [doc];
        }
        for (const raw of raws) {
            const card = parseCard(record(raw), file, module);
            if (set.byId.has(card.id)) {
                set.problems.push({ file, message: `card ${card.id} is defined twice` });
            }
            set.byId.set(card.id, card);
            set.cards.push(card);
        }
    }
    return set;
}

/**
 * The wave of every card: 1 when it depends on nothing, else one more than its latest dependency.
 * Cards in a cycle or with a missing dependency get no wave; the validator reports them.
 */
export function waves(set: CardSet): Map<string, number> {
    const result = new Map<string, number>();
    const visiting = new Set<string>();
    const visit = (id: string): number => {
        const known = result.get(id);
        if (known !== undefined) {
            return known;
        }
        const card = set.byId.get(id);
        if (!card || visiting.has(id)) {
            return Number.NaN;
        }
        visiting.add(id);
        let wave = 1;
        for (const dep of card.depends_on) {
            wave = Math.max(wave, visit(dep) + 1);
        }
        visiting.delete(id);
        result.set(id, wave);
        return wave;
    };
    for (const card of set.cards) {
        visit(card.id);
    }
    return result;
}

/** The card that builds each operation, keyed `Service.operation`. */
export function implementers(set: CardSet): Map<string, string> {
    const result = new Map<string, string>();
    for (const card of set.cards) {
        for (const key of card.implements) {
            result.set(key, card.id);
        }
    }
    return result;
}

/**
 * The cards that must merge before this card merges: the cards it depends on (it starts after
 * them) and the cards that build the operations it calls. A screen is built on the generated mocks,
 * but it merges only once its services are on main, so an org deployed from main never shows a
 * "not built yet" answer.
 */
export function mergesAfter(card: Card, builtBy: Map<string, string>): string[] {
    const waits = new Set(card.depends_on);
    for (const key of card.consumes) {
        const builder = builtBy.get(key);
        if (builder && builder !== card.id) {
            waits.add(builder);
        }
    }
    return [...waits].sort((a, b) => a.localeCompare(b, 'en', { numeric: true }));
}
