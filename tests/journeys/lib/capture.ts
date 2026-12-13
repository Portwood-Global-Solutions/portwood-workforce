// Screenshot capture for how-to articles.
//
// captureStep(page, 'set-up-a-development-org', 3, { highlight: page.getByRole('button', { name: 'Setup' }) })
// saves docs/how-to/images/set-up-a-development-org/step-03.png.
//
// Every capture:
//   - runs in a context with deviceScaleFactor 2 (set in playwright.config.ts),
//   - waits for Lightning to settle,
//   - replaces volatile text (dates, times, record Ids, usernames, emails, org domains)
//     with fixed stand-ins in every frame, so pictures do not change from run to run
//     and never show a real username or Id,
//   - paints solid boxes over anything listed in `mask`.

import { existsSync, mkdirSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import type { Frame, Locator, Page } from '@playwright/test';

/** The repo root: the nearest folder at or above the working folder that holds sfdx-project.json. */
export const REPO_ROOT = findRepoRoot(process.cwd());
export const IMAGE_ROOT = join(REPO_ROOT, 'docs', 'how-to', 'images');
const SLUG = /^[a-z0-9]+(?:-[a-z0-9]+)*$/;
const MASK_COLOR = '#C9CED6';
const HIGHLIGHT = '3px solid #D9480F';

export interface Redaction {
    /** A regular expression source, matched globally against visible text. */
    pattern: string;
    flags?: string;
    replacement: string;
}

export interface CaptureOptions {
    /** Screenshot only this element instead of the viewport. */
    target?: Locator;
    /** Draw an outline around the thing the step tells the reader to click. */
    highlight?: Locator;
    /** Paint a solid box over these elements (charts with live numbers, avatars). */
    mask?: Locator[];
    /** Set false to skip the built-in text redaction. Defaults to true. */
    redact?: boolean;
    /** Extra text replacements on top of the built-in ones. */
    extraRedactions?: Redaction[];
    /** Capture the whole scrollable page. Defaults to false (the viewport only). */
    fullPage?: boolean;
}

/** Built-in replacements. Order matters: emails before domains, ISO dates before times. */
export const DEFAULT_REDACTIONS: Redaction[] = [
    { pattern: '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}', replacement: 'user@example.com' },
    {
        pattern:
            '\\b[a-z0-9-]+(?:\\.[a-z0-9-]+)*\\.(?:my\\.salesforce|lightning\\.force|my\\.salesforce-setup|scratch\\.my\\.salesforce)\\.com\\b',
        replacement: 'your-org.my.salesforce.com'
    },
    {
        pattern:
            '\\b(?=[A-Za-z0-9]{15}(?:[A-Za-z0-9]{3})?\\b)(?=[A-Za-z0-9]*\\d)[A-Za-z0-9]{5}0[A-Za-z0-9]{9}(?:[A-Za-z0-9]{3})?\\b',
        replacement: '000000000000000'
    },
    {
        pattern: '\\b\\d{4}-\\d{2}-\\d{2}(?:[T ]\\d{2}:\\d{2}(?::\\d{2}(?:\\.\\d+)?)?Z?)?\\b',
        replacement: '2026-01-15'
    },
    { pattern: '\\b\\d{1,2}/\\d{1,2}/\\d{2,4}\\b', replacement: '1/15/2026' },
    {
        pattern: '\\b(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Sept|Oct|Nov|Dec)[a-z]*\\.? \\d{1,2},? \\d{4}\\b',
        replacement: 'Jan 15, 2026'
    },
    { pattern: '\\b\\d{1,2}:\\d{2}(?::\\d{2})?(?:\\s?[AaPp]\\.?[Mm]\\.?)?', replacement: '9:00 AM' }
];

function findRepoRoot(start: string): string {
    let dir = resolve(start);
    while (!existsSync(join(dir, 'sfdx-project.json'))) {
        const parent = dirname(dir);
        if (parent === dir) {
            throw new Error('Run the journeys from inside the Portwood Workforce repo.');
        }
        dir = parent;
    }
    return dir;
}

/** The file a step's screenshot lives in. */
export function stepImagePath(article: string, stepNumber: number): string {
    if (!SLUG.test(article)) {
        throw new Error(`Article slug "${article}" must be lowercase words joined by dashes.`);
    }
    if (!Number.isInteger(stepNumber) || stepNumber < 1 || stepNumber > 99) {
        throw new Error(`Step number ${stepNumber} must be a whole number from 1 to 99.`);
    }
    return join(IMAGE_ROOT, article, `step-${String(stepNumber).padStart(2, '0')}.png`);
}

/** Waits until a Lightning page has stopped loading: spinners gone, fonts ready. */
export async function waitForLightning(page: Page): Promise<void> {
    await page.waitForLoadState('domcontentloaded');
    // Lightning keeps a long-poll open, so network idle may never come. Give it a short chance.
    await page.waitForLoadState('networkidle', { timeout: 10_000 }).catch(() => undefined);
    for (const frame of page.frames()) {
        await frame
            .waitForFunction(
                () => {
                    const spinners = Array.from(document.querySelectorAll('.slds-spinner, .slds-spinner_container'));
                    return spinners.every((el) => (el as HTMLElement).offsetParent === null);
                },
                undefined,
                { timeout: 15_000 }
            )
            .catch(() => undefined);
    }
    await page.evaluate(() => document.fonts.ready).catch(() => undefined);
}

/** Replaces volatile text in one frame, walking open shadow roots too. */
async function redactFrame(frame: Frame, redactions: Redaction[]): Promise<void> {
    await frame
        .evaluate((rules) => {
            const compiled = rules.map((r) => ({ re: new RegExp(r.pattern, r.flags ?? 'g'), to: r.replacement }));
            const fix = (text: string): string => compiled.reduce((t, r) => t.replace(r.re, r.to), text);
            const visit = (root: Node): void => {
                const walker = document.createTreeWalker(root, NodeFilter.SHOW_ELEMENT | NodeFilter.SHOW_TEXT);
                let node: Node | null = walker.currentNode;
                while (node) {
                    if (node.nodeType === Node.TEXT_NODE) {
                        const before = node.nodeValue ?? '';
                        const after = fix(before);
                        if (after !== before) {
                            node.nodeValue = after;
                        }
                    } else {
                        const el = node as HTMLElement;
                        if (el instanceof HTMLInputElement || el instanceof HTMLTextAreaElement) {
                            const value = fix(el.value);
                            if (value !== el.value) {
                                el.value = value;
                            }
                        }
                        if (el.shadowRoot) {
                            visit(el.shadowRoot);
                        }
                    }
                    node = walker.nextNode();
                }
            };
            visit(document.documentElement);
            const style = document.createElement('style');
            style.textContent = '*, *::before, *::after { caret-color: transparent !important; }';
            document.head?.appendChild(style);
        }, redactions)
        .catch(() => undefined);
}

/**
 * Takes the screenshot for one article step and saves it as
 * docs/how-to/images/<article>/step-NN.png. Returns the saved path.
 */
export async function captureStep(
    page: Page,
    article: string,
    stepNumber: number,
    opts: CaptureOptions = {}
): Promise<string> {
    const file = stepImagePath(article, stepNumber);
    mkdirSync(dirname(file), { recursive: true });
    await waitForLightning(page);

    if (opts.redact !== false) {
        const rules = [...DEFAULT_REDACTIONS, ...(opts.extraRedactions ?? [])].map((r) => ({
            ...r,
            flags: r.flags ?? 'g'
        }));
        for (const frame of page.frames()) {
            await redactFrame(frame, rules);
        }
    }
    if (opts.highlight) {
        await opts.highlight.evaluate((el, outline) => {
            (el as HTMLElement).style.outline = outline;
            (el as HTMLElement).style.outlineOffset = '2px';
        }, HIGHLIGHT);
    }

    const shot = {
        path: file,
        animations: 'disabled' as const,
        caret: 'hide' as const,
        scale: 'device' as const,
        mask: opts.mask ?? [],
        maskColor: MASK_COLOR
    };
    if (opts.target) {
        await opts.target.screenshot(shot);
    } else {
        await page.screenshot({ ...shot, fullPage: opts.fullPage ?? false });
    }

    if (opts.highlight) {
        await opts.highlight.evaluate((el) => {
            (el as HTMLElement).style.outline = '';
            (el as HTMLElement).style.outlineOffset = '';
        });
    }
    return file;
}

export interface TerminalStep {
    /** The command, exactly as the reader types it. */
    command: string;
    /** What the reader should see after it runs. Keep it short. */
    output?: string[];
    /** Text in the window title bar. Defaults to "Terminal". */
    title?: string;
}

/**
 * For steps a reader does at a command line (clone, install, create a scratch org).
 * Draws the command and its expected output in a plain terminal window and saves
 * it like any other step. The same redactions apply, so no real username or Id shows.
 */
export async function captureTerminal(
    page: Page,
    article: string,
    stepNumber: number,
    step: TerminalStep
): Promise<string> {
    const terminal = await page.context().newPage();
    try {
        await terminal.setViewportSize({ width: 960, height: 540 });
        await terminal.setContent(terminalHtml(step));
        const win = terminal.locator('.window');
        return await captureStep(terminal, article, stepNumber, { target: win });
    } finally {
        await terminal.close();
    }
}

function escapeHtml(text: string): string {
    return text.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
}

function terminalHtml(step: TerminalStep): string {
    const lines = [
        `<div class="cmd"><span class="prompt">$</span> ${escapeHtml(step.command)}</div>`,
        ...(step.output ?? []).map((l) => `<div class="out">${escapeHtml(l) || '&nbsp;'}</div>`),
        '<div class="cmd"><span class="prompt">$</span> <span class="cursor"></span></div>'
    ].join('');
    // System fonts only: no web fonts, no outside requests.
    return `<!doctype html><html><head><meta charset="utf-8"><style>
body { margin: 0; padding: 24px; background: #F3F4F6; font-family: -apple-system, "Segoe UI", Roboto, sans-serif; }
.window { width: 880px; border-radius: 10px; overflow: hidden; box-shadow: 0 4px 16px rgba(0,0,0,.18); background: #1F2430; }
.bar { height: 34px; background: #2C3240; display: flex; align-items: center; padding: 0 12px; gap: 8px; color: #C9CED6; font-size: 13px; }
.dot { width: 12px; height: 12px; border-radius: 50%; }
.title { flex: 1; text-align: center; margin-right: 52px; }
.body { padding: 18px 20px 22px; font: 15px/1.6 ui-monospace, Menlo, Consolas, monospace; color: #E6E9EF; white-space: pre-wrap; word-break: break-word; }
.prompt { color: #7FD88F; }
.out { color: #AEB6C4; }
.cursor { display: inline-block; width: 9px; height: 17px; background: #E6E9EF; vertical-align: text-bottom; }
</style></head><body><div class="window"><div class="bar"><span class="dot" style="background:#FF5F57"></span><span class="dot" style="background:#FEBC2E"></span><span class="dot" style="background:#28C840"></span><span class="title">${escapeHtml(step.title ?? 'Terminal')}</span></div><div class="body">${lines}</div></div></body></html>`;
}
