// Reads the parts of the rest of the score that contracts refer to: picklist values in score/model,
// email templates in score/templates, and label keys in score/labels. Enums can take their values
// from a picklist or from the template list, so a contract never drifts from the model.

import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { parse } from 'yaml';

export const TEMPLATE_DIR = join('score', 'templates');

type Raw = Record<string, unknown>;

function isRecord(value: unknown): value is Raw {
    return typeof value === 'object' && value !== null && !Array.isArray(value);
}

function yamlFiles(dir: string): string[] {
    return existsSync(dir)
        ? readdirSync(dir)
              .filter((name) => name.endsWith('.yaml'))
              .sort()
        : [];
}

function readYaml(path: string): unknown {
    try {
        return parse(readFileSync(path, 'utf8'));
    } catch {
        return undefined;
    }
}

/** One picklist field in score/model: `Object.Field` and its values in order. */
export interface Picklist {
    key: string;
    object: string;
    field: string;
    values: string[];
}

/** Every picklist and multi-select picklist field in score/model, keyed by `Object__c.Field__c`. */
export function loadPicklists(root: string): Map<string, Picklist> {
    const dir = join(root, 'score', 'model');
    const result = new Map<string, Picklist>();
    const valueSetDoc = readYaml(join(dir, 'value-sets.yaml'));
    const valueSets = isRecord(valueSetDoc) && isRecord(valueSetDoc.valueSets) ? valueSetDoc.valueSets : {};
    for (const name of yamlFiles(dir)) {
        const doc = readYaml(join(dir, name));
        const objects = isRecord(doc) && isRecord(doc.objects) ? doc.objects : {};
        for (const [object, body] of Object.entries(objects)) {
            const fields = isRecord(body) && isRecord(body.fields) ? body.fields : {};
            for (const [field, spec] of Object.entries(fields)) {
                const shared =
                    isRecord(spec) && typeof spec.valueSet === 'string' ? valueSets[spec.valueSet] : undefined;
                const list = isRecord(shared) ? shared.values : isRecord(spec) ? spec.values : undefined;
                if (!Array.isArray(list)) {
                    continue;
                }
                const values = list.map((item: unknown) => (isRecord(item) ? String(item.value) : String(item)));
                result.set(`${object}.${field}`, { key: `${object}.${field}`, object, field, values });
            }
        }
    }
    return result;
}

/** One email template in score/templates/<module>.yaml. */
export interface Template {
    key: string;
    file: string;
    audience: string;
    when: string;
    subject: string;
    body: string;
    merge: string[];
    /** The merge values marked `secret: true`: they go only into the sent email, never into a log. */
    secret: string[];
    /** The operations that send it (Service.operation). */
    sentBy: string[];
    optOut: string;
    /**
     * A conversation template (A21): one person writing to another, such as a staff reply. Its logged
     * Message body is the `message` merge value only, it is never held, and it fails at the daily limit.
     */
    conversation: boolean;
}

export const TEMPLATE_AUDIENCES = ['volunteer', 'guardian', 'staff', 'referee', 'supervisor', 'contact', 'requester'];
export const TEMPLATE_OPT_OUT = ['urgent', 'transactional', 'reminder', 'operational', 'news'];

/** Only these services may send an urgent template (no opt-out, no quiet hours): sign-in and email change. */
export const URGENT_SENDERS = ['PortalIdentity'];

/**
 * The secret merge names. Messaging keeps the same list until a generated catalog replaces it, so a
 * template that uses one of these names must mark it secret, and a template may mark only these secret.
 * Add a name here (and in Messaging) before marking it.
 */
export const SECRET_MERGE_NAMES = [
    'loginLink',
    'loginDigits',
    'joinLink',
    'approveLink',
    'verifyLink',
    'myDataLink',
    'manageLink',
    'actionKey',
    'confirmLink',
    'cancelLink',
    'formLink',
    'inviteLink'
];

/** A merge value named like a key or code is always secret. */
const KEY_NAME = /(Digits|Key|Token|Code|Secret)$/;

/** A merge value named like a link. */
const LINK_NAME = /(?:^l|L)ink$/;

/**
 * The problems with one template's secret merge values (score/templates/README.md): the names in
 * SECRET_MERGE_NAMES are secret wherever they appear and are the only ones that may be; a value named like
 * a key or code is secret everywhere; and every link in a template an identity service sends, or in an
 * urgent one, is secret too, because those links sign a person in or change their email.
 * @param template the template
 * @returns one message per problem
 */
export function secretProblems(template: Template): string[] {
    const sentBy = template.sentBy;
    const problems: string[] = [];
    const identity = sentBy.some((op) => URGENT_SENDERS.includes(op.split('.')[0] ?? ''));
    for (const name of template.secret) {
        if (!SECRET_MERGE_NAMES.includes(name)) {
            problems.push(
                `merge ${name} is marked secret but is not in SECRET_MERGE_NAMES; add it there and in Messaging`
            );
        }
    }
    for (const name of template.merge) {
        const secret = template.secret.includes(name);
        if (SECRET_MERGE_NAMES.includes(name) && !secret) {
            problems.push(`merge ${name} is a secret name; mark it { name: ${name}, secret: true }`);
        } else if (KEY_NAME.test(name) && !secret) {
            problems.push(`merge ${name} is a key or code; mark it { name: ${name}, secret: true }`);
        } else if (LINK_NAME.test(name) && !secret && (identity || template.optOut === 'urgent')) {
            problems.push(
                `merge ${name} is a link in identity or urgent mail; mark it { name: ${name}, secret: true }`
            );
        }
    }
    const others = sentBy.filter((op) => !URGENT_SENDERS.includes(op.split('.')[0] ?? ''));
    if (template.optOut === 'urgent' && (sentBy.length === 0 || others.length > 0)) {
        problems.push(`optOut urgent is only for templates that ${URGENT_SENDERS.join(', ')} alone sends`);
    }
    return problems;
}

/**
 * One merge entry: a plain name, or { name, secret }.
 * @param item the YAML entry
 * @returns its name and whether it is secret, or a problem
 */
function mergeEntry(item: unknown): { name: string; secret: boolean } | { problem: string } {
    if (typeof item === 'string') {
        return { name: item, secret: false };
    }
    if (isRecord(item) && typeof item.name === 'string' && typeof item.secret === 'boolean') {
        const extra = Object.keys(item).filter((key) => key !== 'name' && key !== 'secret');
        if (extra.length === 0) {
            return { name: item.name, secret: item.secret };
        }
    }
    return { problem: 'a merge entry is a name or { name: <name>, secret: true }' };
}

/** Every email template, in file order. */
export function loadTemplates(root: string): { templates: Template[]; problems: { file: string; message: string }[] } {
    const dir = join(root, TEMPLATE_DIR);
    const templates: Template[] = [];
    const problems: { file: string; message: string }[] = [];
    for (const name of yamlFiles(dir)) {
        const file = `score/templates/${name}`;
        const doc = readYaml(join(dir, name));
        if (!isRecord(doc) || !isRecord(doc.templates)) {
            problems.push({ file, message: 'expected a templates map' });
            continue;
        }
        for (const [key, spec] of Object.entries(doc.templates)) {
            const body = isRecord(spec) ? spec : {};
            const merge: string[] = [];
            const secret: string[] = [];
            for (const item of Array.isArray(body.merge) ? body.merge : []) {
                const entry = mergeEntry(item);
                if ('problem' in entry) {
                    problems.push({ file, message: `templates.${key}.merge: ${entry.problem}` });
                    continue;
                }
                merge.push(entry.name);
                if (entry.secret) {
                    secret.push(entry.name);
                }
            }
            templates.push({
                key,
                file,
                audience: String(body.audience ?? ''),
                when: String(body.when ?? ''),
                subject: String(body.subject ?? ''),
                body: String(body.body ?? ''),
                merge,
                secret,
                sentBy: Array.isArray(body.sentBy) ? body.sentBy.map((item: unknown) => String(item)) : [],
                optOut: String(body.optOut ?? ''),
                conversation: body.conversation === true
            });
        }
    }
    return { templates, problems };
}

/** One entry in score/labels: its English text (both plural forms joined) and its custom label name. */
export interface LabelEntry {
    key: string;
    en: string;
    /** Spanish, both plural forms joined. */
    es: string;
    customLabel?: string;
}

/** Every label entry in score/labels, keyed by catalog key. */
export function loadLabels(root: string): Map<string, LabelEntry> {
    const dir = join(root, 'score', 'labels');
    const result = new Map<string, LabelEntry>();
    for (const name of yamlFiles(dir)) {
        const doc = readYaml(join(dir, name));
        if (!isRecord(doc)) {
            continue;
        }
        for (const [key, spec] of Object.entries(doc)) {
            if (!isRecord(spec)) {
                continue;
            }
            const plural = isRecord(spec.plural) ? spec.plural : undefined;
            const text = (lang: 'en' | 'es'): string =>
                plural
                    ? Object.values(plural)
                          .map((form) => (isRecord(form) ? String(form[lang] ?? '') : ''))
                          .join(' ')
                    : String(spec[lang] ?? '');
            const entry: LabelEntry = { key, en: text('en'), es: text('es') };
            if (typeof spec.customLabel === 'string') {
                entry.customLabel = spec.customLabel;
            }
            result.set(key, entry);
        }
    }
    return result;
}

/** Lower case with everything but letters and digits removed, for comparing near-identical values. */
export function normalized(text: string): string {
    return text.toLowerCase().replace(/[^a-z0-9]/g, '');
}

/** A contract's `picklists:` entry: the enum takes its values from a model picklist. */
export interface PicklistLink {
    file: string;
    enumName: string;
    /** `Object__c.Field__c`, or `none` when the enum only looks like a picklist. */
    field: string;
    /** True when the enum may list only some of the picklist's values (an input that accepts a few). */
    subset: boolean;
}

/** Every `picklists:` entry in score/contracts, read from the raw files. */
export function loadPicklistLinks(root: string): {
    links: PicklistLink[];
    problems: { file: string; message: string }[];
} {
    const dir = join(root, 'score', 'contracts');
    const links: PicklistLink[] = [];
    const problems: { file: string; message: string }[] = [];
    for (const name of yamlFiles(dir)) {
        const file = `score/contracts/${name}`;
        const doc = readYaml(join(dir, name));
        if (!isRecord(doc) || doc.picklists === undefined) {
            continue;
        }
        if (!isRecord(doc.picklists)) {
            problems.push({ file, message: 'picklists: expected a map from enum name to Object__c.Field__c' });
            continue;
        }
        for (const [enumName, spec] of Object.entries(doc.picklists)) {
            if (typeof spec === 'string') {
                links.push({ file, enumName, field: spec, subset: false });
            } else if (isRecord(spec) && typeof spec.field === 'string') {
                links.push({ file, enumName, field: spec.field, subset: spec.subset === true });
            } else {
                problems.push({
                    file,
                    message: `picklists.${enumName}: expected Object__c.Field__c or { field, subset }`
                });
            }
        }
    }
    return { links, problems };
}

interface EnumLike {
    name: string;
    values: string[];
    source: string;
}

function placeholders(text: string): string[] {
    return [...text.matchAll(/\{([A-Za-z0-9]+)\}/g)].map((match) => match[1] ?? '');
}

/**
 * Checks that tie the contracts to the rest of the score:
 * - an enum linked to a picklist lists exactly the picklist's values, in order (or only some of
 *   them, for a `subset` link);
 * - an enum that looks like a picklist (half or more of its values match one, ignoring case and
 *   spacing) is linked, so the two can never drift apart; `none` marks a deliberate look-alike;
 * - every email template names a real audience, real operations, and subject and body labels whose
 *   placeholders it lists under `merge`;
 * - every templateKey an acceptance scenario uses is a defined template.
 */
export function checkScore(
    enums: Map<string, EnumLike>,
    operations: Set<string>,
    root: string
): { file: string; message: string }[] {
    const problems: { file: string; message: string }[] = [];
    const picklists = loadPicklists(root);
    const { links, problems: linkProblems } = loadPicklistLinks(root);
    problems.push(...linkProblems);
    const linked = new Set<string>();
    for (const link of links) {
        linked.add(link.enumName);
        const def = enums.get(link.enumName);
        if (!def) {
            problems.push({ file: link.file, message: `picklists.${link.enumName}: no enum by that name` });
            continue;
        }
        if (def.source !== link.file) {
            problems.push({
                file: link.file,
                message: `picklists.${link.enumName}: the enum is defined in ${def.source}`
            });
        }
        if (link.field === 'none') {
            continue;
        }
        const picklist = picklists.get(link.field);
        if (!picklist) {
            problems.push({
                file: link.file,
                message: `picklists.${link.enumName}: ${link.field} is not a picklist in score/model`
            });
            continue;
        }
        if (link.subset) {
            const extra = def.values.filter((value) => !picklist.values.includes(value));
            if (extra.length > 0) {
                problems.push({
                    file: link.file,
                    message: `enum ${def.name}: ${extra.join(', ')} not in ${link.field} (${picklist.values.join(', ')})`
                });
            }
        } else if (def.values.join('|') !== picklist.values.join('|')) {
            problems.push({
                file: link.file,
                message: `enum ${def.name} is [${def.values.join(', ')}] but ${link.field} is [${picklist.values.join(', ')}]`
            });
        }
    }
    for (const def of enums.values()) {
        if (linked.has(def.name) || def.values.length === 0) {
            continue;
        }
        const mine = new Set(def.values.map(normalized));
        let best: { key: string; common: number } | undefined;
        for (const picklist of picklists.values()) {
            const theirs = new Set(picklist.values.map(normalized));
            const common = [...mine].filter((value) => theirs.has(value)).length;
            const ratio = common / Math.max(mine.size, theirs.size);
            const bestRatio = best === undefined ? -1 : best.common;
            if (common >= 2 && common * 2 >= mine.size && ratio > bestRatio) {
                best = { key: picklist.key, common: ratio };
            }
        }
        if (best !== undefined) {
            problems.push({
                file: def.source,
                message:
                    `enum ${def.name} looks like ${best.key}; link it under picklists: so the values ` +
                    `match, or write ${def.name}: none there if they mean something else`
            });
        }
    }
    const labels = loadLabels(root);
    const { templates, problems: templateProblems } = loadTemplates(root);
    problems.push(...templateProblems);
    const seen = new Map<string, string>();
    for (const template of templates) {
        const where = `templates.${template.key}`;
        const prior = seen.get(template.key);
        if (prior !== undefined) {
            problems.push({ file: template.file, message: `${where}: already defined in ${prior}` });
        }
        seen.set(template.key, template.file);
        if (!/^PW_[A-Z][A-Za-z0-9]*(?:_[A-Z0-9][A-Za-z0-9]*)*$/.test(template.key) || template.key.length > 80) {
            problems.push({
                file: template.file,
                message: `${where}: keys look like PW_Shift_Confirmation (80 at most)`
            });
        }
        if (!TEMPLATE_AUDIENCES.includes(template.audience)) {
            problems.push({
                file: template.file,
                message: `${where}.audience: one of ${TEMPLATE_AUDIENCES.join(', ')}`
            });
        }
        if (!TEMPLATE_OPT_OUT.includes(template.optOut)) {
            problems.push({ file: template.file, message: `${where}.optOut: one of ${TEMPLATE_OPT_OUT.join(', ')}` });
        }
        if (template.conversation && (!template.merge.includes('message') || template.secret.length > 0)) {
            problems.push({
                file: template.file,
                message: `${where}.conversation: a conversation template lists message under merge and has no secret value`
            });
        }
        if (template.conversation && template.optOut !== 'transactional') {
            problems.push({ file: template.file, message: `${where}.conversation: optOut must be transactional` });
        }
        if (template.when.trim() === '') {
            problems.push({ file: template.file, message: `${where}.when: say when it is sent` });
        }
        for (const part of ['subject', 'body'] as const) {
            const label = labels.get(template[part]);
            if (!label) {
                problems.push({
                    file: template.file,
                    message: `${where}.${part}: no label ${template[part]} in score/labels`
                });
                continue;
            }
            if (label.customLabel === undefined) {
                problems.push({
                    file: template.file,
                    message: `${where}.${part}: ${template[part]} needs a customLabel (Apex reads it)`
                });
            }
            // One paragraph: Messaging lays out the email, and a line break in a catalog string
            // leaves part of the built Console bundle without a source map (the uibundle scan).
            if (/[\r\n]/.test(label.en + label.es)) {
                problems.push({
                    file: template.file,
                    message: `${where}.${part}: ${template[part]} has a line break; write one paragraph`
                });
            }
            for (const name of placeholders(label.en)) {
                if (!template.merge.includes(name)) {
                    problems.push({
                        file: template.file,
                        message: `${where}.${part}: {${name}} is not listed under merge`
                    });
                }
            }
        }
    }
    const sentBy = new Map<string, string[]>();
    for (const template of templates) {
        for (const message of secretProblems(template)) {
            problems.push({ file: template.file, message: `templates.${template.key}: ${message}` });
        }
    }
    for (const name of yamlFiles(join(root, TEMPLATE_DIR))) {
        const doc = readYaml(join(root, TEMPLATE_DIR, name));
        const map = isRecord(doc) && isRecord(doc.templates) ? doc.templates : {};
        for (const [key, spec] of Object.entries(map)) {
            const list =
                isRecord(spec) && Array.isArray(spec.sentBy) ? spec.sentBy.map((item: unknown) => String(item)) : [];
            sentBy.set(key, list);
            if (list.length === 0) {
                problems.push({
                    file: `score/templates/${name}`,
                    message: `templates.${key}.sentBy: name the operations that send it`
                });
            }
            for (const op of list) {
                if (!operations.has(op)) {
                    problems.push({
                        file: `score/templates/${name}`,
                        message: `templates.${key}.sentBy: no operation ${op}`
                    });
                }
            }
        }
    }
    const featureDir = join(root, 'score', 'acceptance');
    if (existsSync(featureDir)) {
        for (const name of readdirSync(featureDir)
            .filter((file) => file.endsWith('.feature'))
            .sort()) {
            const text = readFileSync(join(featureDir, name), 'utf8');
            for (const match of text.matchAll(/"templateKey"\s*:\s*"([^"]+)"/g)) {
                const key = match[1] ?? '';
                if (!seen.has(key)) {
                    problems.push({
                        file: `score/acceptance/${name}`,
                        message: `templateKey ${key} is not in score/templates`
                    });
                }
            }
        }
    }
    return problems;
}
