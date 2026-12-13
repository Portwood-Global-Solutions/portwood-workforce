// WCAG 2.1 contrast check for the color pairs listed in score/design/tokens.json.
// Run on its own to print the table: node tools/generators/tokens/contrast.ts
import { readFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { resolveToken, themedTokenMap, tokenMap, type ContrastPair, type TokenFile, type TokenValue } from './lib.ts';

export interface ContrastResult extends ContrastPair {
    /** The theme the pair was checked under; left out for the defaults. */
    theme?: string;
    fgValue: string;
    bgValue: string;
    ratio: number;
    pass: boolean;
}

/** Parses #RGB or #RRGGBB into 0-255 channels. */
export function parseHex(value: string): [number, number, number] {
    const match = /^#([0-9a-f]{3}|[0-9a-f]{6})$/i.exec(String(value).trim());
    if (!match) throw new Error(`${value} is not a solid #RGB or #RRGGBB color.`);
    let hex = match[1] ?? '';
    if (hex.length === 3) hex = [...hex].map((c) => c + c).join('');
    const channel = (i: number) => parseInt(hex.slice(i, i + 2), 16);
    return [channel(0), channel(2), channel(4)];
}

/** WCAG 2.1 relative luminance. */
export function luminance(hex: string): number {
    const [r, g, b] = parseHex(hex).map((c) => {
        const s = c / 255;
        return s <= 0.03928 ? s / 12.92 : ((s + 0.055) / 1.055) ** 2.4;
    });
    return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

/** Contrast ratio between two colors, from 1 to 21. */
export function contrastRatio(a: string, b: string): number {
    const la = luminance(a);
    const lb = luminance(b);
    return (Math.max(la, lb) + 0.05) / (Math.min(la, lb) + 0.05);
}

/**
 * Checks every pair in tokens.contrast. AA needs 4.5 for text and 3 for
 * large text, icons, control edges, and focus rings; a pair may not ask for
 * less than 3.
 */
export function checkContrast(tokens: TokenFile): ContrastResult[] {
    const maps: Array<[string | undefined, Map<string, TokenValue>]> = [
        [undefined, tokenMap(tokens)],
        ...Object.keys(tokens.themes ?? {}).map((name): [string, Map<string, TokenValue>] => [
            name,
            themedTokenMap(tokens, name)
        ])
    ];
    return maps.flatMap(([theme, map]) => checkPairs(tokens, map, theme));
}

function checkPairs(tokens: TokenFile, map: Map<string, TokenValue>, theme: string | undefined): ContrastResult[] {
    return (tokens.contrast ?? []).map((pair) => {
        if (typeof pair.min !== 'number' || pair.min < 3) {
            throw new Error(`Contrast pair ${pair.fg} on ${pair.bg} must ask for at least 3.`);
        }
        const fg = resolveToken(pair.fg, map);
        const bg = resolveToken(pair.bg, map);
        const ratio = contrastRatio(fg, bg);
        return { ...pair, ...(theme ? { theme } : {}), fgValue: fg, bgValue: bg, ratio, pass: ratio >= pair.min };
    });
}

export function formatContrastTable(results: ContrastResult[]): string {
    const rows = results.map((r) =>
        [
            r.pass ? 'pass' : 'FAIL',
            r.ratio.toFixed(2).padStart(5),
            `>= ${r.min}`.padEnd(6),
            `${r.fg} (${r.fgValue})`,
            'on',
            `${r.bg} (${r.bgValue})`,
            `- ${r.use}${r.theme ? ` (theme ${r.theme})` : ''}`
        ].join(' ')
    );
    return rows.join('\n');
}

function main(): void {
    const root = resolve(dirname(fileURLToPath(import.meta.url)), '../../..');
    const tokens = JSON.parse(readFileSync(resolve(root, 'score/design/tokens.json'), 'utf8')) as TokenFile;
    const results = checkContrast(tokens);
    process.stdout.write(`${formatContrastTable(results)}\n`);
    const failed = results.filter((r) => !r.pass);
    process.stdout.write(
        failed.length
            ? `\n${failed.length} of ${results.length} pairs fail WCAG 2.1 AA.\n`
            : `\nAll ${results.length} pairs meet WCAG 2.1 AA.\n`
    );
    process.exitCode = failed.length ? 1 : 0;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
    main();
}
