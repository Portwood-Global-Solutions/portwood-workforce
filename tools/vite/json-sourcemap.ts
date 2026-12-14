// A Vite build plugin both React UI bundles share (PW_Console and PW_Portal).
//
// It loads a bundle's own JSON files (the generated message catalog) as a module whose sourcemap
// points every token back to the JSON file. Vite's JSON plugin emits no sourcemap, and Code
// Analyzer's uibundle engine reports shipped code that maps to no source.
//
// It is typed without Vite's types so the repository's root TypeScript check can read it: the
// object it returns fits Vite's Plugin.

import { readFile } from 'node:fs/promises';
import { sep } from 'node:path';

const BASE64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
const SUFFIX = '.pw-json.js';

/** One sourcemap number, as base64 VLQ. */
export function vlq(value: number): string {
    let rest = value < 0 ? (-value << 1) | 1 : value << 1;
    let out = '';
    do {
        let digit = rest & 31;
        rest >>>= 5;
        if (rest > 0) digit |= 32;
        out += BASE64[digit];
    } while (rest > 0);
    return out;
}

/** A key the minifier writes without quotes ({"path": 1} becomes {path:1}). */
const BARE_KEY = /^(?:[A-Za-z_$][\w$]*|0|[1-9]\d*)$/;

/**
 * The column where each JSON token on one line starts, and the column it maps to. JSON strings
 * never span lines. A key the minifier unquotes maps to its first letter, so the shipped `path`
 * points at `path`, not at a quote (the uibundle engine checks that tokens match their source).
 */
export function tokenStarts(line: string): [number, number][] {
    const starts: [number, number][] = [];
    let col = 0;
    while (col < line.length) {
        const ch = line[col] ?? '';
        if (/\s/.test(ch)) {
            col += 1;
        } else if (ch === '"') {
            const start = col;
            col += 1;
            while (col < line.length && line[col] !== '"') col += line[col] === '\\' ? 2 : 1;
            col += 1;
            const isKey = /^\s*:/.test(line.slice(col));
            const bare = isKey && BARE_KEY.test(line.slice(start + 1, col - 1));
            starts.push([start, bare ? start + 1 : start]);
        } else if ('{}[],:'.includes(ch)) {
            starts.push([col, col]);
            col += 1;
        } else {
            starts.push([col, col]);
            while (col < line.length && !/[\s{}[\],:"]/.test(line[col] ?? '')) col += 1;
        }
    }
    return starts;
}

/** A version 3 sourcemap, as Rollup takes it. */
export interface SourceMap {
    version: number;
    sources: string[];
    sourcesContent: string[];
    names: string[];
    mappings: string;
}

/** The module for one JSON file, with a sourcemap from every token to the JSON. */
export function jsonModule(file: string, json: string): { code: string; map: SourceMap } {
    JSON.parse(json);
    // Line 1 is the export, so JSON line n is module line n + 1.
    const mapLines = [''];
    let sourceLine = 0;
    let sourceCol = 0;
    json.split('\n').forEach((text, line) => {
        let generatedCol = 0;
        const segments = tokenStarts(text).map(([col, mapsTo]) => {
            const segment = vlq(col - generatedCol) + vlq(0) + vlq(line - sourceLine) + vlq(mapsTo - sourceCol);
            generatedCol = col;
            sourceLine = line;
            sourceCol = mapsTo;
            return segment;
        });
        mapLines.push(segments.join(','));
    });
    return {
        code: `export default (\n${json}\n);\n`,
        map: { version: 3, sources: [file], sourcesContent: [json], names: [], mappings: mapLines.join(';') }
    };
}

/** The part of Vite's plugin context this plugin uses. */
interface ResolveContext {
    resolve(
        source: string,
        importer?: string,
        options?: Record<string, unknown>
    ): Promise<{ id: string; external?: boolean | 'absolute' | 'relative' } | null>;
}

/**
 * The plugin, for JSON files under `srcDir` (an absolute path to the bundle's src folder).
 * Only the build uses it; Vitest and the dev server read JSON the usual way.
 */
export function jsonWithSourcemap(srcDir: string) {
    const root = srcDir.endsWith(sep) ? srcDir : srcDir + sep;
    return {
        name: 'pw-json-sourcemap',
        apply: 'build' as const,
        enforce: 'pre' as const,
        async resolveId(this: ResolveContext, source: string, importer: string | undefined, options: object) {
            if (!source.endsWith('.json') || !importer) return null;
            const resolved = await this.resolve(source, importer, { ...options, skipSelf: true });
            if (!resolved || resolved.external || !resolved.id.startsWith(root)) return null;
            return resolved.id + SUFFIX;
        },
        async load(id: string) {
            if (!id.endsWith(SUFFIX)) return null;
            const file = id.slice(0, -SUFFIX.length);
            return jsonModule(file, await readFile(file, 'utf8'));
        }
    };
}
