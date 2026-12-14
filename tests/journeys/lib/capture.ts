// Screenshot capture for how-to articles.
//
// captureStep(page, 'set-up-a-development-org', 3, { highlight: page.getByRole('button', { name: 'Setup' }) })
// saves docs/how-to/images/set-up-a-development-org/step-03.png.
//
// Every capture:
//   - runs in a context with deviceScaleFactor 2 (set in playwright.config.ts),
//   - waits for Lightning to settle,
//   - replaces what identifies a person or the org (emails and usernames, org domains,
//     record Ids) with fixed stand-ins in every frame; dates and times stay real, because
//     a step often needs to show them,
//   - on a Lightning page, crops below the Salesforce chrome (the Scratch Org bar, the
//     global header with search and avatar, the app bar) so none of it shows,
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
    /** Crop to this part of the page, with a little room around it, instead of the whole body. */
    region?: Locator;
    /** Draw an outline around the thing the step tells the reader to click. */
    highlight?: Locator;
    /** Paint a solid box over these elements (charts with live numbers, avatars). */
    mask?: Locator[];
    /** Set false to skip the built-in text redaction. Defaults to true. */
    redact?: boolean;
    /** Extra text replacements on top of the built-in ones, such as DATE_REDACTIONS. */
    extraRedactions?: Redaction[];
    /** Capture the whole scrollable page. Defaults to false (the viewport only). */
    fullPage?: boolean;
}

/** Built-in replacements: only what identifies a person or the org. Emails go before domains. */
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
    }
];

/**
 * Fixed stand-ins for dates and times. Not applied by default; pass them in extraRedactions
 * only for a step whose dates do not matter to the reader. ISO dates go before times.
 */
export const DATE_REDACTIONS: Redaction[] = [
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
/** Salesforce chrome at the top of a Lightning page: the Scratch Org bar, the global header, the app bar. */
const CHROME = [
    '#oneHeader',
    '.oneHeader',
    '.slds-global-header_container',
    'header[role="banner"]',
    'one-appnav',
    '.oneAppNavContainer',
    '.slds-context-bar',
    '.oneSystemMessage',
    '.slds-notify_alert'
].join(', ');

/** Room left around a region crop, in CSS pixels. */
const REGION_MARGIN = 16;

export interface Box {
    x: number;
    y: number;
    width: number;
    height: number;
}

/**
 * The part of the viewport to keep. Starts below the lowest piece of chrome (chrome sits in the top
 * band of the page, so lower matches are ignored); with a region, it is the region plus a margin,
 * kept below the chrome and inside the viewport. Returns undefined when there is nothing to cut.
 */
export function clipBelowChrome(
    chrome: Box[],
    viewport: { width: number; height: number },
    region?: Box
): Box | undefined {
    const band = viewport.height / 3;
    const top = Math.ceil(
        chrome.filter((b) => b.height > 0 && b.y < band).reduce((low, b) => Math.max(low, b.y + b.height), 0)
    );
    if (!region) {
        return top > 0 ? { x: 0, y: top, width: viewport.width, height: viewport.height - top } : undefined;
    }
    const x = Math.max(0, Math.floor(region.x - REGION_MARGIN));
    const y = Math.max(top, Math.floor(region.y - REGION_MARGIN));
    const right = Math.min(viewport.width, Math.ceil(region.x + region.width + REGION_MARGIN));
    const bottom = Math.min(viewport.height, Math.ceil(region.y + region.height + REGION_MARGIN));
    return { x, y, width: Math.max(1, right - x), height: Math.max(1, bottom - y) };
}

/** True when the box sits wholly inside the clip, so the reader can see it. */
export function insideClip(box: Box, clip: Box): boolean {
    return (
        box.x >= clip.x &&
        box.y >= clip.y &&
        box.x + box.width <= clip.x + clip.width &&
        box.y + box.height <= clip.y + clip.height
    );
}

/** Finds the Salesforce chrome on the page and works out the crop that leaves it out. */
async function chromeClip(page: Page, region?: Locator): Promise<Box | undefined> {
    const viewport = page.viewportSize();
    if (!viewport) {
        return undefined;
    }
    const chrome = await page
        .locator(CHROME)
        .evaluateAll((els) =>
            els
                .filter((el) => (el as HTMLElement).offsetParent !== null || getComputedStyle(el).position === 'fixed')
                .map((el) => {
                    const r = el.getBoundingClientRect();
                    return { x: r.x, y: r.y, width: r.width, height: r.height };
                })
        )
        .catch(() => [] as Box[]);
    let area: Box | undefined;
    if (region) {
        await region.scrollIntoViewIfNeeded();
        area = (await region.boundingBox()) ?? undefined;
    }
    return clipBelowChrome(chrome, viewport, area);
}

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
        let clip = opts.fullPage ? undefined : await chromeClip(page, opts.region);
        // The thing the step points at must be in the picture: if the crop or the fold hides it,
        // scroll it to the middle of the page and work out the crop again.
        if (clip && opts.highlight && !opts.region) {
            const box = await opts.highlight.boundingBox();
            if (box && !insideClip(box, clip)) {
                await opts.highlight.evaluate((el) => el.scrollIntoView({ block: 'center', inline: 'nearest' }));
                await waitForLightning(page);
                clip = await chromeClip(page);
            }
        }
        await page.screenshot({ ...shot, fullPage: opts.fullPage ?? false, ...(clip ? { clip } : {}) });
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
