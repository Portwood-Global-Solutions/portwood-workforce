// The pure parts of the regression skeleton generator: reading scenarios from the feature files,
// deciding which spec each scenario belongs in, writing a skeleton, and reading test titles back.

/** One scenario from score/acceptance/*.feature. */
export interface Scenario {
    name: string;
    feature: string;
    line: number;
    tags: string[];
    /** The Given, When, Then, And, and But lines, with any doc string or table under them. */
    steps: string[];
}

/** The parts of a task card the generator needs. */
export interface SpecCard {
    id: string;
    title: string;
    status: string;
    ui?: string;
    api?: string;
}

export type Kind = 'api' | 'ui';

/** One regression spec a card names, and the scenarios it must hold a test for. */
export interface PlannedSpec {
    card: SpecCard;
    kind: Kind;
    path: string;
    scenarios: Scenario[];
}

const SCENARIO = /^(?:Scenario|Scenario Outline|Example):\s*(.+)$/;
const FENCE = /^("""|```)/;

/** Reads the scenarios of one feature file. Tags above `Feature:` belong to the file, not a scenario. */
export function parseFeature(text: string, feature: string): Scenario[] {
    const scenarios: Scenario[] = [];
    let pending: string[] = [];
    let current: Scenario | undefined;
    let inDocString = false;
    let indent = 0;
    const lines = text.split(/\r?\n/);
    lines.forEach((raw, index) => {
        const line = raw.trim();
        if (inDocString) {
            current?.steps.push(`  ${raw.slice(Math.min(indent, raw.length - raw.trimStart().length))}`.trimEnd());
            if (FENCE.test(line)) {
                inDocString = false;
            }
            return;
        }
        if (line.length === 0 || line.startsWith('#')) {
            return;
        }
        if (line.startsWith('@')) {
            current = undefined;
            pending.push(...line.split(/\s+/).filter((tag) => tag.startsWith('@')));
            return;
        }
        const match = SCENARIO.exec(line);
        if (match?.[1]) {
            current = { name: match[1].trim(), feature, line: index + 1, tags: pending, steps: [] };
            scenarios.push(current);
            pending = [];
            return;
        }
        if (/^(Feature|Background|Rule):/.test(line)) {
            current = undefined;
            pending = [];
            return;
        }
        if (!current) {
            return;
        }
        if (FENCE.test(line)) {
            inDocString = true;
            indent = raw.length - raw.trimStart().length;
            current.steps.push(`  ${line}`);
        } else if (line.startsWith('|')) {
            current.steps.push(`  ${line}`);
        } else {
            current.steps.push(line);
        }
    });
    return scenarios;
}

/** Every card ID a scenario is tagged with. */
export function cardTags(scenario: Scenario): string[] {
    return scenario.tags.filter((tag) => tag.startsWith('@card:')).map((tag) => tag.slice('@card:'.length));
}

/**
 * Which of a card's specs hold a scenario: the API spec when it is tagged @api, the UI spec when it is
 * tagged @ui. A scenario with neither tag, or with only a tag the card has no spec for, goes to the
 * card's API spec (or its UI spec when it has no API spec), so every scenario has a home.
 */
export function kindsFor(scenario: Scenario, card: SpecCard): Kind[] {
    const kinds: Kind[] = [];
    if (scenario.tags.includes('@api') && card.api) {
        kinds.push('api');
    }
    if (scenario.tags.includes('@ui') && card.ui) {
        kinds.push('ui');
    }
    if (kinds.length === 0) {
        kinds.push(card.api ? 'api' : 'ui');
    }
    return kinds;
}

/** The specs every card names, each with the scenarios that belong in it. */
export function planSpecs(cards: SpecCard[], scenarios: Scenario[]): PlannedSpec[] {
    const byCard = new Map<string, Scenario[]>();
    for (const scenario of scenarios) {
        for (const id of cardTags(scenario)) {
            byCard.set(id, [...(byCard.get(id) ?? []), scenario]);
        }
    }
    const specs: PlannedSpec[] = [];
    for (const card of cards) {
        for (const kind of ['api', 'ui'] as const) {
            const path = card[kind];
            if (!path) {
                continue;
            }
            const mine = (byCard.get(card.id) ?? []).filter((scenario) => kindsFor(scenario, card).includes(kind));
            specs.push({ card, kind, path, scenarios: mine });
        }
    }
    return specs;
}

/** The title a scenario's test carries in a card's spec. Playwright reads `@card:<ID>` as a tag. */
export function testTitle(scenario: Scenario, cardId: string): string {
    return `${scenario.name} @card:${cardId}`;
}

function quote(text: string): string {
    return `'${text.replace(/\\/g, '\\\\').replace(/'/g, "\\'")}'`;
}

function comment(text: string, indent: string): string {
    return `${indent}//${text ? ` ${text}` : ''}`;
}

/** The skeleton of one spec: one test.fixme per scenario, with its steps as comments. */
export function renderSkeleton(spec: PlannedSpec): string {
    const { card, kind } = spec;
    const what = kind === 'api' ? 'API, through the Apex REST resources' : 'UI, through the screens';
    const features = [...new Set(spec.scenarios.map((scenario) => scenario.feature))].sort();
    const lines = [
        `// Regression script for ${card.id} (${what}): ${card.title}.`,
        `// Skeleton written by tools/generators/regression from the @card:${card.id} scenarios in`,
        `// ${features.length > 0 ? features.join(', ') : 'score/acceptance'}. Each test.fixme is a scenario that is not built yet;`,
        `// the card's builder turns each one into a real test and keeps its title. The generator never`,
        '// rewrites this file once it exists (tests/regression/README.md).',
        '',
        "import { test } from '../../lib/fixtures.ts';",
        '',
        `test.describe(${quote(`${card.id} ${card.title}`)}, () => {`
    ];
    spec.scenarios.forEach((scenario, index) => {
        if (index > 0) {
            lines.push('');
        }
        lines.push(`    test.fixme(${quote(testTitle(scenario, card.id))}, { tag: '@${kind}' }, async () => {`);
        lines.push(comment(`Tags: ${scenario.tags.join(' ')}`, '        '));
        for (const step of scenario.steps) {
            lines.push(comment(step, '        '));
        }
        lines.push('    });');
    });
    lines.push('});', '');
    return lines.join('\n');
}

const TITLE =
    /\btest(?:\.(?:fixme|skip|only|fail|slow))?\s*\(\s*(?:'((?:[^'\\\n]|\\.)*)'|"((?:[^"\\\n]|\\.)*)"|`((?:[^`\\$]|\\.)*)`)/g;

/** The titles of the tests in a spec file (test, test.fixme, test.skip, ...; not describe or step). */
export function testTitles(source: string): string[] {
    const titles: string[] = [];
    for (const match of source.matchAll(TITLE)) {
        const raw = match[1] ?? match[2] ?? match[3] ?? '';
        titles.push(raw.replace(/\\(.)/g, '$1'));
    }
    return titles;
}

const NOT_RUN = /\btest(?:\.describe)?\.(?:fixme|skip)\s*\(/g;

/** How many tests or groups a spec marks fixme or skip. */
export function notRunCount(source: string): number {
    return [...source.matchAll(NOT_RUN)].length;
}

/**
 * The code to paste into a spec for a scenario it is missing. The @api or @ui tag also keeps a
 * scenario's API and UI skeletons from being the same code, which Code Analyzer's copy-paste check
 * would flag.
 */
export function missingSnippet(scenario: Scenario, cardId: string, kind: Kind): string {
    return [
        `    test.fixme(${quote(testTitle(scenario, cardId))}, { tag: '@${kind}' }, async () => {`,
        ...scenario.steps.map((step) => comment(step, '        ')),
        '    });'
    ].join('\n');
}
