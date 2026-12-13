// The pure parts of the Apex coverage gate (scripts/ci/apex-tests.ts): reading Apex source without its
// comments and strings, telling test classes apart, telling whether a class has any line to cover,
// and judging one class against the gate. No sf calls here, so node --test can cover all of it.

export interface CoverageRow {
    name: string;
    coveredPercent: number;
    totalLines: number;
    totalCovered: number;
}

export interface GateResult {
    passed: boolean;
    detail: string;
}

/**
 * Apex source with every comment and string literal replaced by spaces, keeping line breaks, so later
 * scans never match a word inside a doc comment or a string.
 */
export function stripCommentsAndStrings(source: string): string {
    let out = '';
    let i = 0;
    while (i < source.length) {
        const char = source[i];
        const next = source[i + 1];
        if (char === '/' && next === '*') {
            const end = source.indexOf('*/', i + 2);
            const stop = end === -1 ? source.length : end + 2;
            out += source.slice(i, stop).replace(/[^\n]/g, ' ');
            i = stop;
        } else if (char === '/' && next === '/') {
            const end = source.indexOf('\n', i);
            const stop = end === -1 ? source.length : end;
            out += ' '.repeat(stop - i);
            i = stop;
        } else if (char === "'") {
            let j = i + 1;
            while (j < source.length && source[j] !== "'" && source[j] !== '\n') {
                j += source[j] === '\\' ? 2 : 1;
            }
            const stop = Math.min(j + 1, source.length);
            out += `'${' '.repeat(Math.max(stop - i - 2, 0))}${stop - i >= 2 ? "'" : ''}`;
            i = stop;
        } else {
            out += char;
            i += 1;
        }
    }
    return out;
}

const TYPE_DECLARATION = /\b(class|interface|enum)\s+([A-Za-z_]\w*)/i;
const ANNOTATION = /@([A-Za-z_]\w*)\s*(\([^)]*\))?\s*$/;
const MODIFIER =
    /\b(public|private|protected|global|virtual|abstract|with|without|inherited|sharing|static|final|override|transient|testmethod)\s*$/i;

/** The annotations written on the first (outermost) type declaration, lower-cased, without the @. */
export function outerAnnotations(source: string): string[] {
    const code = stripCommentsAndStrings(source);
    const match = TYPE_DECLARATION.exec(code);
    if (!match) {
        return [];
    }
    let head = code.slice(0, match.index).trimEnd();
    const annotations: string[] = [];
    for (;;) {
        const modifier = MODIFIER.exec(head);
        if (modifier) {
            head = head.slice(0, modifier.index).trimEnd();
            continue;
        }
        const annotation = ANNOTATION.exec(head);
        if (annotation?.[1]) {
            annotations.push(annotation[1].toLowerCase());
            head = head.slice(0, annotation.index).trimEnd();
            continue;
        }
        break;
    }
    return annotations.reverse();
}

/** A test class carries @IsTest on its class declaration. Triggers are never test classes. */
export function isTestSource(file: string, source: string): boolean {
    if (file.endsWith('.trigger')) {
        return false;
    }
    return outerAnnotations(source).includes('istest');
}

/** Drops every balanced `{ ... }` group found inside a class body, leaving the body's own declarations. */
function topLevelOfBody(code: string): { body: string; blocks: string[] } {
    const open = code.indexOf('{');
    if (open === -1) {
        return { body: '', blocks: [] };
    }
    let depth = 0;
    let body = '';
    const blocks: string[] = [];
    let blockStart = -1;
    for (let i = open + 1; i < code.length; i++) {
        const char = code[i];
        if (char === '{') {
            if (depth === 0) {
                blockStart = i;
                body += '{}';
            }
            depth += 1;
        } else if (char === '}') {
            if (depth === 0) {
                break;
            }
            depth -= 1;
            if (depth === 0) {
                blocks.push(code.slice(blockStart, i + 1));
            }
        } else if (depth === 0) {
            body += char;
        }
    }
    return { body, blocks };
}

const ACCESSOR_BLOCK = /^\{\s*((public|private|protected|global)?\s*(get|set)\s*;\s*)*\}$/i;

/**
 * Whether Apex could count any line of this class or trigger as coverable: a method, constructor, or
 * initializer block with a body, a property accessor with a body, or a field with an initializer.
 * Interfaces, enums, and classes of plain fields and `{ get; set; }` properties have none, so the
 * platform reports no coverage for them (or 0 of 0 lines).
 */
export function hasCoverableLines(file: string, source: string): boolean {
    if (file.endsWith('.trigger')) {
        return true;
    }
    const code = stripCommentsAndStrings(source);
    const declaration = TYPE_DECLARATION.exec(code);
    if (!declaration?.[1] || declaration[1].toLowerCase() !== 'class') {
        return false;
    }
    return bodyHasCoverableLines(code.slice(declaration.index));
}

/** `code` starts at a class declaration; true when its body (or a nested class's body) has a coverable line. */
function bodyHasCoverableLines(code: string): boolean {
    const { body, blocks } = topLevelOfBody(code);
    // A field initializer at class level: `Type name = value;` (not `==`, `!=`, `<=`, `>=`).
    const declarations = body.replace(/@\w+\s*\([^)]*\)/g, ' ');
    if (declarations.split(/[;{}]/).some((statement) => /[^=!<>]=[^=]/.test(statement))) {
        return true;
    }
    const heads = body.split('{}');
    return blocks.some((block, index) => {
        if (block.slice(1, -1).trim().length === 0 || ACCESSOR_BLOCK.test(block.replace(/\s+/g, ' '))) {
            return false;
        }
        const head = heads[index] ?? '';
        const nested = /\b(class|interface|enum)\s+[A-Za-z_]\w*[^;()]*$/i.exec(head);
        if (nested?.[1]) {
            return nested[1].toLowerCase() === 'class' && bodyHasCoverableLines(`class Nested ${block}`);
        }
        return true;
    });
}

/**
 * Judges one class against the gate. A class with no line to cover (0 of 0 lines reported, or no row
 * and no coverable line in its source) passes; every class with lines must reach `minimum` percent.
 */
export function judge(row: CoverageRow | undefined, coverable: boolean, minimum: number): GateResult {
    if (row && row.totalLines === 0) {
        return { passed: true, detail: 'no lines to cover (0/0)' };
    }
    if (!row) {
        return coverable
            ? { passed: false, detail: 'no coverage reported, but the class has lines to cover' }
            : { passed: true, detail: 'no lines to cover' };
    }
    return {
        passed: row.coveredPercent >= minimum,
        detail: `${row.coveredPercent}% (${row.totalCovered}/${row.totalLines} lines)`
    };
}
