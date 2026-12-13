// Reads the English text of a label from score/labels, so a regression script checks the words a
// person sees without copying them. A label is found by its key (common.action.next) or, for the
// error labels, by its custom label name (PW_Error_Not_Implemented).

import { readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';
import { parse } from 'yaml';
import { REPO_ROOT } from '../../journeys/lib/capture.ts';

interface Entry {
    en?: string;
    customLabel?: string;
}

let byKey: Map<string, string> | undefined;
let byCustomLabel: Map<string, string> | undefined;

function load(): void {
    byKey = new Map();
    byCustomLabel = new Map();
    const folder = join(REPO_ROOT, 'score', 'labels');
    for (const name of readdirSync(folder).filter((file) => file.endsWith('.yaml'))) {
        const document = (parse(readFileSync(join(folder, name), 'utf8')) ?? {}) as Record<string, Entry>;
        for (const [key, entry] of Object.entries(document)) {
            if (typeof entry?.en !== 'string') {
                continue;
            }
            byKey.set(key, entry.en);
            if (entry.customLabel) {
                byCustomLabel.set(entry.customLabel, entry.en);
            }
        }
    }
}

/** The English text of a label key, with any {placeholders} filled in. */
export function label(key: string, params: Record<string, string | number> = {}): string {
    if (!byKey) {
        load();
    }
    const text = byKey?.get(key);
    if (text === undefined) {
        throw new Error(`No label "${key}" in score/labels.`);
    }
    return text.replace(/\{(\w+)\}/g, (whole, name: string) => (name in params ? String(params[name]) : whole));
}

/** The English text of an error label, by its custom label name. */
export function errorLabel(customLabel: string): string {
    if (!byCustomLabel) {
        load();
    }
    const text = byCustomLabel?.get(customLabel);
    if (text === undefined) {
        throw new Error(`No label with customLabel ${customLabel} in score/labels.`);
    }
    return text;
}

/**
 * A pattern that matches a label's text with each {placeholder} standing for any text. Spaces match
 * any space, because the browser may print a narrow no-break space in times like 9:00 AM.
 */
export function labelPattern(key: string, params: Record<string, string | number> = {}): RegExp {
    const text = label(key, params);
    const source = text
        .split(/(\{\w+\})/)
        .map((part) =>
            /^\{\w+\}$/.test(part) ? '(.+?)' : part.replace(/[.*+?^${}()|[\]\\]/g, '\\$&').replace(/ /g, '\\s')
        )
        .join('');
    return new RegExp(`^${source}$`);
}
