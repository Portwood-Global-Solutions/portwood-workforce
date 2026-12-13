// Shared parser for how-to articles in docs/how-to/.
// Used by tools/docs/lint-articles.ts and tools/generators/help/index.ts,
// so the lint and the in-app help always read an article the same way.
// Runs with plain `node` (Node 22.18 or later strips the types).

import { readFileSync, readdirSync, existsSync } from 'node:fs';
import { join, basename } from 'node:path';
import { parse as parseYaml } from 'yaml';

export const ARTICLE_DIR = 'docs/how-to';

const FRONT_MATTER = /^---\r?\n([\s\S]*?)\r?\n---\r?\n/;
const STEP_HEADING = /^### Step (\d+): (.+)$/;
const IMAGE_LINE = /^!\[([^\]]*)\]\(([^)\s]+)\)\s*$/;
const OPEN_LINE = /^\*\*Open this screen:\*\*\s*\[([^\]]+)\]\(([^)\s]+)\)\s*$/;

export interface FrontMatter {
    slug?: string;
    title?: string;
    audience?: string;
    module?: string;
    cards?: unknown;
    prerequisites?: unknown;
    next?: string;
    deep_links?: unknown;
}

export interface Line {
    line: number;
    text: string;
}

export interface CodeBlock extends Line {
    closed?: boolean;
}

export interface Step {
    number: number;
    title: string;
    line: number;
    paragraphs: Line[];
    code: CodeBlock[];
    tips: Line[];
    image: { alt: string; src: string; line: number } | null;
    open: { label: string; href: string; line: number } | null;
    extra: Line[];
    instruction: string;
}

export interface Section {
    name: string;
    line: number;
    lines: Line[];
}

export interface Article {
    file: string;
    slug: string;
    frontMatter: FrontMatter | null;
    frontMatterError: string | null;
    title: string | null;
    titleLine: number;
    sections: Section[];
    steps: Step[];
    body: string;
    bodyStart: number;
    lines: string[];
}

export interface Reading {
    grade: number;
    sentences: number;
    words: number;
    syllables: number;
}

/** Lists article files (not README.md, not files that start with an underscore). */
export function listArticleFiles(root: string): string[] {
    const dir = join(root, ARTICLE_DIR);
    if (!existsSync(dir)) {
        return [];
    }
    return readdirSync(dir)
        .filter((name) => name.endsWith('.md') && name !== 'README.md' && !name.startsWith('_'))
        .sort()
        .map((name) => join(dir, name));
}

function asFrontMatter(value: unknown): FrontMatter {
    return value !== null && typeof value === 'object' && !Array.isArray(value) ? (value as FrontMatter) : {};
}

/** Reads one article into a plain object with its front matter, sections, and steps. */
export function parseArticle(file: string): Article {
    const raw = readFileSync(file, 'utf8').replace(/\r\n/g, '\n');
    const article: Article = {
        file,
        slug: basename(file, '.md'),
        frontMatter: null,
        frontMatterError: null,
        title: null,
        titleLine: 0,
        sections: [],
        steps: [],
        body: raw,
        bodyStart: 1,
        lines: []
    };

    const fm = FRONT_MATTER.exec(raw);
    if (fm) {
        try {
            article.frontMatter = asFrontMatter(parseYaml(fm[1]));
        } catch (error) {
            article.frontMatterError = error instanceof Error ? error.message : String(error);
        }
        article.body = raw.slice(fm[0].length);
        article.bodyStart = fm[0].split('\n').length;
    }

    const lines = stripComments(article.body).split('\n');
    article.lines = lines;
    let section: Section | null = null;
    let step: Step | null = null;
    let inFence = false;

    lines.forEach((line, index) => {
        const lineNo = article.bodyStart + index;
        if (line.startsWith('```')) {
            inFence = !inFence;
            if (step) {
                if (inFence) {
                    step.code.push({ line: lineNo, text: '' });
                } else if (step.code.length > 0) {
                    step.code[step.code.length - 1].closed = true;
                }
            }
            return;
        }
        if (inFence) {
            if (step && step.code.length > 0) {
                const block = step.code[step.code.length - 1];
                block.text += (block.text ? '\n' : '') + line;
            }
            return;
        }
        if (line.startsWith('# ') && article.title === null) {
            article.title = line.slice(2).trim();
            article.titleLine = lineNo;
            return;
        }
        if (line.startsWith('## ')) {
            section = { name: line.slice(3).trim(), line: lineNo, lines: [] };
            article.sections.push(section);
            step = null;
            return;
        }
        const heading = STEP_HEADING.exec(line);
        if (heading && section && section.name === 'Steps') {
            step = {
                number: Number(heading[1]),
                title: heading[2].trim(),
                line: lineNo,
                paragraphs: [],
                code: [],
                tips: [],
                image: null,
                open: null,
                extra: [],
                instruction: ''
            };
            article.steps.push(step);
            return;
        }
        if (section) {
            section.lines.push({ line: lineNo, text: line });
        }
        if (!step || line.trim() === '') {
            return;
        }
        const image = IMAGE_LINE.exec(line.trim());
        const open = OPEN_LINE.exec(line.trim());
        if (image) {
            step.image = { alt: image[1], src: image[2], line: lineNo };
        } else if (open) {
            step.open = { label: open[1], href: open[2], line: lineNo };
        } else if (line.startsWith('>')) {
            step.tips.push({ line: lineNo, text: line.replace(/^>\s?/, '') });
        } else if (line.startsWith('### ') || line.startsWith('#### ')) {
            step.extra.push({ line: lineNo, text: line });
        } else {
            step.paragraphs.push({ line: lineNo, text: line.trim() });
        }
    });

    for (const s of article.steps) {
        s.instruction = s.paragraphs.length > 0 ? s.paragraphs[0].text : '';
    }
    return article;
}

/** Removes HTML comments but keeps line count, so line numbers stay right. */
export function stripComments(text: string): string {
    return text.replace(/<!--[\s\S]*?-->/g, (match) => match.replace(/[^\n]/g, ''));
}

/** Turns inline Markdown into plain words for reading-level checks. */
export function plainText(markdown: string): string {
    return markdown
        .replace(/`[^`]*`/g, 'it')
        .replace(/!\[[^\]]*\]\([^)]*\)/g, '')
        .replace(/\[([^\]]+)\]\([^)]*\)/g, '$1')
        .replace(/\*\*|__|\*|_/g, '')
        .replace(/\{\{[a-z]+\}\}\S*/g, '')
        .trim();
}

/**
 * Collects the prose of an article: paragraphs, list items, tips, and step
 * instructions. Skips headings, code, images, tables, and lines that are only a link.
 */
export function proseSegments(article: Article): string[] {
    const segments: string[] = [];
    let inFence = false;
    for (const line of article.lines) {
        if (line.startsWith('```')) {
            inFence = !inFence;
            continue;
        }
        const trimmed = line.trim();
        const skip =
            inFence ||
            trimmed === '' ||
            trimmed.startsWith('#') ||
            trimmed.startsWith('|') ||
            IMAGE_LINE.test(trimmed) ||
            OPEN_LINE.test(trimmed) ||
            /^\[[^\]]+\]\([^)]*\)\.?$/.test(trimmed);
        if (skip) {
            continue;
        }
        const text = plainText(trimmed.replace(/^(?:[-*+]|\d+\.|>)\s+/, ''));
        if (text) {
            segments.push(text);
        }
    }
    return segments;
}

/** Counts syllables in one English word with a small, offline rule set. */
export function countSyllables(word: string): number {
    let w = word.toLowerCase().replace(/[^a-z]/g, '');
    if (w === '') {
        return /\d/.test(word) ? 1 : 0;
    }
    if (w.length <= 3) {
        return 1;
    }
    w = w.replace(/(?:[^laeiouy]es|[^laeiouy]ed|[^laeiouy]e)$/, (m) => m.charAt(0));
    w = w.replace(/^y/, '');
    const groups = w.match(/[aeiouy]{1,2}/g);
    return Math.max(1, groups ? groups.length : 1);
}

export function wordsOf(text: string): string[] {
    return text.match(/[A-Za-z0-9][A-Za-z0-9'’]*/g) ?? [];
}

/** Splits text into sentences. Each segment (paragraph or list item) ends a sentence. */
export function sentencesOf(segment: string): string[] {
    return segment
        .split(/[.!?]+(?=\s|$)/)
        .map((s) => s.trim())
        .filter((s) => wordsOf(s).length > 0);
}

/** Flesch-Kincaid grade level over a list of prose segments. */
export function fleschKincaid(segments: string[]): Reading {
    let sentences = 0;
    let words = 0;
    let syllables = 0;
    for (const segment of segments) {
        for (const sentence of sentencesOf(segment)) {
            const ws = wordsOf(sentence);
            sentences += 1;
            words += ws.length;
            syllables += ws.reduce((sum, w) => sum + countSyllables(w), 0);
        }
    }
    if (words === 0 || sentences === 0) {
        return { grade: 0, sentences, words, syllables };
    }
    const grade = 0.39 * (words / sentences) + 11.8 * (syllables / words) - 15.59;
    return { grade: Math.round(grade * 10) / 10, sentences, words, syllables };
}

/** Image path every step must use. */
export function expectedImage(slug: string, number: number): string {
    return `images/${slug}/step-${String(number).padStart(2, '0')}.png`;
}
