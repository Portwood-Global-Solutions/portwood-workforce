/**
 * A close estimate of PMD's CyclomaticComplexity for Apex, so the generators can keep every class
 * they write under Code Analyzer's limit (A45). PMD reports a class whose total (the sum of its own
 * methods' cyclomatic complexity, inner classes counted on their own) reaches CLASS_REPORT_LEVEL.
 *
 * Each method or constructor counts 1, plus 1 for each if, for, while, catch, ternary `?`, switch
 * `when` (not `when else`), `&&`, and `||`. Comments and string literals are ignored. The estimate
 * matches PMD on the generated classes; it is not a full Apex parser.
 */

/** PMD's default classReportLevel: a class whose total reaches this is reported. */
export const CLASS_REPORT_LEVEL = 40;

/** The total a generated class may reach: one under PMD's level. */
export const CLASS_COMPLEXITY_LIMIT = CLASS_REPORT_LEVEL - 1;

/** Removes comments and the contents of string literals, keeping line breaks. */
function stripCommentsAndStrings(source: string): string {
    let out = '';
    let i = 0;
    while (i < source.length) {
        const two = source.slice(i, i + 2);
        if (two === '//') {
            while (i < source.length && source[i] !== '\n') i++;
        } else if (two === '/*') {
            const end = source.indexOf('*/', i + 2);
            const stop = end === -1 ? source.length : end + 2;
            out += source.slice(i, stop).replace(/[^\n]/g, ' ');
            i = stop;
        } else if (source[i] === "'") {
            out += "''";
            i++;
            while (i < source.length && source[i] !== "'") {
                i += source[i] === '\\' ? 2 : 1;
            }
            i++;
        } else {
            out += source[i];
            i++;
        }
    }
    return out;
}

/** Counts the decision points in one method body. */
function decisions(body: string): number {
    const patterns = [
        /\bif\s*\(/g,
        /\bfor\s*\(/g,
        /\bwhile\s*\(/g,
        /\bcatch\s*\(/g,
        /\bwhen\b(?!\s+else\b)/g,
        /&&/g,
        /\|\|/g,
        /(?<!\?)\?(?![.?])/g
    ];
    let count = 0;
    for (const pattern of patterns) {
        count += body.match(pattern)?.length ?? 0;
    }
    // `??` and `?.` are not decisions, so neither `?` of `??` counts as a ternary.
    return count;
}

const CLASS_START = /\b(?:class|interface|enum)\s+(\w+)[^{;]*$/;
const METHOD_START = /\)\s*(?:throws\s[\w\s,.]+)?$/;
const CONTROL_START = /\b(?:if|for|while|catch|switch\s+on|when)\b[^;{}]*$/;

/**
 * Estimates each class's total cyclomatic complexity.
 * @param source Apex source
 * @returns the total per class name (outer and inner), in the order the classes appear
 */
export function classComplexities(source: string): Map<string, number> {
    const code = stripCommentsAndStrings(source);
    const totals = new Map<string, number>();
    // Each open brace: a class (its name), a method (its start), or anything else.
    const stack: Array<
        { kind: 'class'; name: string } | { kind: 'method'; start: number; owner: string } | { kind: 'block' }
    > = [];
    let segmentStart = 0;
    for (let i = 0; i < code.length; i++) {
        const char = code[i];
        if (char === '{') {
            const head = code.slice(segmentStart, i).trim();
            const top = stack[stack.length - 1];
            const classMatch = CLASS_START.exec(head);
            if (classMatch !== null && (top === undefined || top.kind === 'class')) {
                const name = classMatch[1] ?? '';
                stack.push({ kind: 'class', name });
                totals.set(name, totals.get(name) ?? 0);
            } else if (top?.kind === 'class' && METHOD_START.test(head) && !CONTROL_START.test(head)) {
                stack.push({ kind: 'method', start: i + 1, owner: top.name });
            } else {
                stack.push({ kind: 'block' });
            }
            segmentStart = i + 1;
        } else if (char === '}') {
            const closed = stack.pop();
            if (closed?.kind === 'method') {
                const body = code.slice(closed.start, i);
                totals.set(closed.owner, (totals.get(closed.owner) ?? 0) + 1 + decisions(body));
            }
            segmentStart = i + 1;
        } else if (char === ';') {
            segmentStart = i + 1;
        }
    }
    return totals;
}

/**
 * Lists the classes in a file whose estimated total reaches PMD's level.
 * @param source Apex source
 * @returns "Name total" for each class over the limit
 */
export function overComplexityLimit(source: string): string[] {
    return [...classComplexities(source)]
        .filter(([, total]) => total > CLASS_COMPLEXITY_LIMIT)
        .map(([name, total]) => `${name} ${total}`);
}
