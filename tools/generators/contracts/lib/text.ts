// Small text helpers shared by the emitters.

export const GENERATOR = 'tools/generators/contracts';

/** Splits text into lines no longer than `width`, breaking at spaces. */
export function wrap(text: string, width: number): string[] {
    const words = text.replace(/\s+/g, ' ').trim().split(' ');
    const lines: string[] = [];
    let line = '';
    for (const word of words) {
        if (!word) {
            continue;
        }
        if (line && line.length + 1 + word.length > width) {
            lines.push(line);
            line = word;
        } else {
            line = line ? `${line} ${word}` : word;
        }
    }
    if (line) {
        lines.push(line);
    }
    return lines;
}

/**
 * Builds a `/** ... *\/` comment. Paragraphs are wrapped and separated by a blank comment line;
 * tags (`@param x ...`) follow the last paragraph without a gap.
 */
export function docComment(indent: string, paragraphs: string[], tags: string[] = [], width = 100): string[] {
    const room = Math.max(40, width - indent.length - 3);
    const body: string[] = [];
    paragraphs
        .filter((text) => text.trim().length > 0)
        .forEach((text, index) => {
            if (index > 0) {
                body.push('');
            }
            body.push(...wrap(text, room));
        });
    for (const tag of tags) {
        const lines = wrap(tag, room);
        body.push(lines[0] ?? '', ...lines.slice(1).map((line) => `    ${line}`));
    }
    return [`${indent}/**`, ...body.map((line) => (line ? `${indent} * ${line}` : `${indent} *`)), `${indent} */`];
}

/** Ends a sentence with a period. */
export function sentence(text: string): string {
    const trimmed = text.trim();
    return /[.!?]$/.test(trimmed) ? trimmed : `${trimmed}.`;
}

/** Joins lines into a file body that ends with one newline and has no trailing spaces. */
export function fileText(lines: string[]): string {
    return `${lines.map((line) => line.replace(/\s+$/, '')).join('\n')}\n`;
}

/** A stable 32-bit FNV-1a hash, used for fake record Ids in fixtures. */
export function stableHash(text: string): number {
    let hash = 0x811c9dc5;
    for (let index = 0; index < text.length; index += 1) {
        hash ^= text.charCodeAt(index);
        hash = Math.imul(hash, 0x01000193) >>> 0;
    }
    return hash;
}
