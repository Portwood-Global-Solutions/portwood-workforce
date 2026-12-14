#!/usr/bin/env node
// Lints the how-to articles in docs/how-to/ and the article names on task cards.
//
//   node tools/docs/lint-articles.ts            check every article
//   node tools/docs/lint-articles.ts --json     print the result as JSON
//
// Runs with plain `node` (Node 22.18 or later strips the types).
//
// It fails (exit 1) when an article:
//   - has no front matter, or a front matter field is missing or wrong
//   - has a step with no screenshot, or the screenshot file is missing
//   - has a step with no "Open this screen" click-through link
//   - names a next article or prerequisite that does not exist
//   - reads above grade 6 (Flesch-Kincaid, computed offline)
// It also fails when a user-facing task card in score/tasks/*.yaml names no article slug.
// It never checks what a picture shows: the pictures leave out the Salesforce header and app bar, so a
// step whose action happens there (search at the top of Salesforce) shows the step's result instead (A40).
// Runs offline, with no network access.

import { existsSync, readdirSync, readFileSync, statSync } from 'node:fs';
import { join, relative, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseAllDocuments } from 'yaml';
import {
    type Article,
    type FrontMatter,
    ARTICLE_DIR,
    listArticleFiles,
    parseArticle,
    proseSegments,
    fleschKincaid,
    sentencesOf,
    expectedImage
} from './article-parser.ts';

interface Problem {
    file: string;
    line: number;
    message: string;
}

interface ArticleResult {
    file: string;
    slug: string;
    steps: number;
    grade: number;
}

type Add = (line: number, message: string) => void;

interface TaskCard {
    id?: string;
    user_facing?: boolean;
    screens?: unknown;
    article?: string | { slug?: string };
}

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const MAX_GRADE = 6;
const AUDIENCES = ['coordinator', 'lead', 'admin', 'volunteer', 'group-leader', 'contributor'];
const SLUG = /^[a-z0-9]+(?:-[a-z0-9]+)*$/;
const MODULE = /^[a-z][a-z0-9]*(?:-[a-z0-9]+)*$/;
const CARD_ID = /^[A-Z][A-Z0-9]*-\d+$/;
const LINK_PREFIXES = ['{{org}}/', '{{site}}/', '{{repo}}', 'https://'];

/** The only Console deep link shape that opens the app: /lightning/n/PW_Console does not. */
const CONSOLE_LINK = /^\{\{org\}\}\/app\/c__PW_Console#\//;
const MIN_ALT_WORDS = 4;

export function lintArticles(root: string = ROOT): { articles: ArticleResult[]; problems: Problem[]; notes: string[] } {
    const problems: Problem[] = [];
    const notes: string[] = [];
    const files = listArticleFiles(root);
    const slugs = new Set(files.map((f) => (f.split('/').pop() ?? '').replace(/\.md$/, '')));
    const results: ArticleResult[] = [];

    for (const file of files) {
        const rel = relative(root, file);
        const add: Add = (line, message) => {
            problems.push({ file: rel, line, message });
        };
        const article = parseArticle(file);
        const fm = article.frontMatter;

        if (article.frontMatterError) {
            add(1, `Front matter is not valid YAML: ${article.frontMatterError}`);
            continue;
        }
        if (!fm) {
            add(1, 'Missing front matter. Copy the block at the top of docs/how-to/_TEMPLATE.md.');
            continue;
        }
        checkFrontMatter(fm, article, slugs, add);

        if (!article.title) {
            add(article.bodyStart, 'Missing the "# Title" line.');
        } else if (fm.title && article.title !== fm.title) {
            add(article.titleLine, `The "# ${article.title}" heading must match the front matter title "${fm.title}".`);
        }

        for (const name of ["Why you'd do this", 'Before you start', 'Steps', "What's next"]) {
            if (!article.sections.some((s) => s.name === name)) {
                add(article.bodyStart, `Missing the "## ${name}" section.`);
            }
        }

        checkSteps(article, fm, root, add);
        checkNext(article, fm, slugs, add);
        checkOrphanImages(article, root, add);

        const reading = fleschKincaid(proseSegments(article));
        if (reading.grade > MAX_GRADE) {
            add(
                article.bodyStart,
                `Reads at grade ${reading.grade}; the limit is ${MAX_GRADE}. Use shorter sentences and shorter words.`
            );
        }
        results.push({ file: rel, slug: article.slug, steps: article.steps.length, grade: reading.grade });
    }

    checkTaskCards(root, slugs, problems, notes);
    return { articles: results, problems, notes };
}

function checkFrontMatter(fm: FrontMatter, article: Article, slugs: Set<string>, add: Add): void {
    const record = fm as Record<string, unknown>;
    const required = ['slug', 'title', 'audience', 'module', 'cards', 'prerequisites', 'next', 'deep_links'];
    for (const key of required) {
        if (record[key] === undefined || record[key] === null || record[key] === '') {
            add(1, `Front matter is missing "${key}".`);
        }
    }
    if (fm.slug !== undefined && fm.slug !== article.slug) {
        add(1, `Front matter slug "${fm.slug}" must match the file name "${article.slug}".`);
    }
    if (fm.slug && !SLUG.test(fm.slug)) {
        add(1, `Slug "${fm.slug}" must be lowercase words joined by dashes.`);
    }
    if (fm.audience !== undefined && !AUDIENCES.includes(fm.audience)) {
        add(1, `Audience "${fm.audience}" must be one of: ${AUDIENCES.join(', ')}.`);
    }
    if (fm.module && !MODULE.test(fm.module)) {
        add(1, `Module "${fm.module}" must be lowercase letters, numbers, and dashes.`);
    }
    if (fm.cards !== undefined && !Array.isArray(fm.cards)) {
        add(1, 'Front matter "cards" must be a list of task card IDs.');
    } else {
        for (const id of (fm.cards as unknown[] | undefined) ?? []) {
            if (!CARD_ID.test(String(id))) {
                add(1, `Card ID "${id}" must look like SCH-014.`);
            }
        }
    }
    if (fm.audience !== 'contributor' && Array.isArray(fm.cards) && fm.cards.length === 0) {
        add(1, 'A feature article must name at least one task card in "cards".');
    }
    if (fm.prerequisites !== undefined && !Array.isArray(fm.prerequisites)) {
        add(1, 'Front matter "prerequisites" must be a list of article slugs.');
    } else {
        for (const slug of (fm.prerequisites as unknown[] | undefined) ?? []) {
            if (typeof slug !== 'string' || !slugs.has(slug)) {
                add(1, `Prerequisite "${slug}" is not an article in ${ARTICLE_DIR}.`);
            }
        }
    }
    if (fm.deep_links !== undefined && !Array.isArray(fm.deep_links)) {
        add(1, 'Front matter "deep_links" must be a list of paths, such as /app/c__PW_Console#/home.');
    } else {
        for (const path of (fm.deep_links as unknown[] | undefined) ?? []) {
            if (typeof path !== 'string' || !path.startsWith('/')) {
                add(1, `Deep link "${path}" must be a path that starts with "/".`);
            } else if (path.includes('PW_Console') && !path.startsWith('/app/c__PW_Console#/')) {
                add(1, `Deep link "${path}" must look like /app/c__PW_Console#/<route>.`);
            }
        }
    }
}

function checkSteps(article: Article, fm: FrontMatter, root: string, add: Add): void {
    const deepLinks = new Set<unknown>(Array.isArray(fm.deep_links) ? fm.deep_links : []);
    const used = new Set<string>();
    if (article.steps.length === 0) {
        add(article.bodyStart, 'The "## Steps" section has no "### Step 1: ..." headings.');
    }
    article.steps.forEach((step, index) => {
        const where = `Step ${step.number}`;
        if (step.number !== index + 1) {
            add(step.line, `${where} is out of order; expected Step ${index + 1}.`);
        }
        if (!step.instruction) {
            add(step.line, `${where} has no instruction sentence.`);
        } else {
            const count = sentencesOf(step.instruction).length;
            if (count !== 1 || step.paragraphs.length !== 1) {
                add(
                    step.line,
                    `${where} must have exactly one sentence of instruction (found ${count} in ${step.paragraphs.length} paragraphs). Move extra detail to a "> Tip:" line.`
                );
            }
        }
        if (!step.image) {
            add(
                step.line,
                `${where} has no screenshot. Add ![Step ${step.number}: ...](${expectedImage(article.slug, step.number)}).`
            );
        } else {
            const want = expectedImage(article.slug, step.number);
            if (step.image.src !== want) {
                add(step.image.line, `${where} screenshot must be ${want}, not ${step.image.src}.`);
            }
            const onDisk = join(root, ARTICLE_DIR, step.image.src);
            if (!existsSync(onDisk) || statSync(onDisk).size === 0) {
                add(
                    step.image.line,
                    `${where} screenshot file is missing: ${ARTICLE_DIR}/${step.image.src}. Run npm run docs:screenshots.`
                );
            }
            const prefix = `Step ${step.number}:`;
            const altWords = step.image.alt.slice(prefix.length).trim().split(/\s+/).filter(Boolean);
            if (!step.image.alt.startsWith(prefix) || altWords.length < MIN_ALT_WORDS) {
                add(
                    step.image.line,
                    `${where} alt text must start with "${prefix}" and describe the screen in at least ${MIN_ALT_WORDS} words.`
                );
            }
        }
        if (!step.open) {
            add(
                step.line,
                `${where} has no click-through link. Add **Open this screen:** [Screen name]({{org}}/path).`
            );
        } else {
            const href = step.open.href;
            if (!LINK_PREFIXES.some((p) => href.startsWith(p))) {
                add(
                    step.open.line,
                    `${where} link must start with {{org}}/, {{site}}/, {{repo}}, or https:// (found ${href}).`
                );
            }
            if (href.includes('PW_Console') && !CONSOLE_LINK.test(href)) {
                add(
                    step.open.line,
                    `${where} Console link must look like {{org}}/app/c__PW_Console#/<route> (found ${href}).`
                );
            }
            if (href.startsWith('{{org}}/')) {
                const path = href.slice('{{org}}'.length);
                used.add(path);
                if (!deepLinks.has(path)) {
                    add(step.open.line, `${where} opens ${path}, which is not listed in the front matter deep_links.`);
                }
            }
        }
        for (const extra of step.extra) {
            add(extra.line, `${where} has a sub-heading; steps hold one instruction, a screenshot, and a link.`);
        }
    });
    for (const path of deepLinks) {
        if (typeof path === 'string' && !used.has(path)) {
            add(1, `Deep link ${path} is listed in front matter but no step opens it.`);
        }
    }
}

function checkNext(article: Article, fm: FrontMatter, slugs: Set<string>, add: Add): void {
    const section = article.sections.find((s) => s.name === "What's next");
    if (!fm.next) {
        return;
    }
    if (fm.next === article.slug) {
        add(1, 'An article cannot name itself as the next article.');
    }
    const target = fm.next === 'index' ? 'README.md' : `${fm.next}.md`;
    if (fm.next !== 'index' && !slugs.has(fm.next)) {
        add(1, `Next article "${fm.next}" does not exist in ${ARTICLE_DIR}.`);
    }
    if (section) {
        const text = section.lines.map((l) => l.text).join('\n');
        if (!text.includes(`](${target})`)) {
            add(section.line, `"## What's next" must link to ${target}.`);
        }
        for (const match of text.matchAll(/\]\(([a-z0-9-]+)\.md\)/g)) {
            if (!slugs.has(match[1])) {
                add(section.line, `"## What's next" links to ${match[1]}.md, which does not exist.`);
            }
        }
    }
}

function checkOrphanImages(article: Article, root: string, add: Add): void {
    const dir = join(root, ARTICLE_DIR, 'images', article.slug);
    if (!existsSync(dir)) {
        return;
    }
    const wanted = new Set(article.steps.map((s) => expectedImage(article.slug, s.number).split('/').pop() ?? ''));
    for (const name of readdirSync(dir)) {
        if (!wanted.has(name)) {
            add(
                1,
                `Screenshot ${ARTICLE_DIR}/images/${article.slug}/${name} belongs to no step. Delete it or add the step.`
            );
        }
    }
}

/**
 * Task cards live in score/tasks/*.yaml. A file may hold one card, a list of
 * cards, or { cards: [...] }. A card is user-facing when it says
 * user_facing: true or lists screens. A user-facing card must name its
 * article as `article: <slug>` (or `article: { slug: <slug> }`).
 */
function checkTaskCards(root: string, slugs: Set<string>, problems: Problem[], notes: string[]): void {
    const dir = join(root, 'score', 'tasks');
    if (!existsSync(dir)) {
        return;
    }
    for (const name of readdirSync(dir)
        .filter((n) => /\.ya?ml$/.test(n))
        .sort()) {
        const rel = `score/tasks/${name}`;
        let docs: unknown[];
        try {
            docs = parseAllDocuments(readFileSync(join(dir, name), 'utf8')).map((d) => d.toJS());
        } catch (error) {
            const reason = error instanceof Error ? error.message : String(error);
            problems.push({ file: rel, line: 1, message: `Task card file is not valid YAML: ${reason}` });
            continue;
        }
        for (const card of docs.flatMap(cardsOf)) {
            const userFacing = card.user_facing === true || (Array.isArray(card.screens) && card.screens.length > 0);
            if (!userFacing) {
                continue;
            }
            const slug = typeof card.article === 'string' ? card.article : card.article?.slug;
            const id = card.id ?? '(no id)';
            if (!slug) {
                problems.push({
                    file: rel,
                    line: 1,
                    message: `Card ${id} is user-facing but names no article slug ("article: <slug>").`
                });
            } else if (!SLUG.test(slug)) {
                problems.push({ file: rel, line: 1, message: `Card ${id} article "${slug}" is not a valid slug.` });
            } else if (!slugs.has(slug)) {
                notes.push(
                    `Card ${id} names article "${slug}", which is not written yet. The card is not done until it is.`
                );
            }
        }
    }
}

function isObject(value: unknown): value is Record<string, unknown> {
    return value !== null && typeof value === 'object' && !Array.isArray(value);
}

function cardsOf(doc: unknown): TaskCard[] {
    if (Array.isArray(doc)) {
        return doc.filter(isObject) as TaskCard[];
    }
    if (isObject(doc) && Array.isArray(doc.cards)) {
        return doc.cards.filter(isObject) as TaskCard[];
    }
    if (isObject(doc) && doc.id) {
        return [doc as TaskCard];
    }
    return [];
}

function main(): void {
    const asJson = process.argv.includes('--json');
    const { articles, problems, notes } = lintArticles(ROOT);
    if (asJson) {
        process.stdout.write(`${JSON.stringify({ articles, problems, notes }, null, 2)}\n`);
    } else {
        for (const a of articles) {
            process.stdout.write(`  ${a.file}: ${a.steps} steps, grade ${a.grade}\n`);
        }
        for (const n of notes) {
            process.stdout.write(`  note: ${n}\n`);
        }
        for (const p of problems) {
            process.stdout.write(`${p.file}:${p.line}: ${p.message}\n`);
        }
        const summary = problems.length === 0 ? 'passed' : `failed with ${problems.length} problem(s)`;
        process.stdout.write(`docs:lint ${summary} (${articles.length} article(s) checked)\n`);
    }
    process.exitCode = problems.length === 0 ? 0 : 1;
}

if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) {
    main();
}
