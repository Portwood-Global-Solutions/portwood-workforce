// Checks a load: every record is in the org with the sample key the generator gave it, and every
// reference field holds the Id of the record the generator meant (so nothing points at the wrong
// parent or at nothing).

import type { Dataset } from './generate.ts';
import type { Manifest } from './manifest.ts';
import type { ObjectDescribe, OrgInfo } from './org.ts';
import type { Plan } from './plan.ts';
import { isReference, sampleKeyField } from './plan.ts';
import { pool, query } from './sf.ts';

export interface VerifyRow {
    readonly type: string;
    readonly expected: number;
    readonly found: number;
    readonly links: number;
    readonly wrongLinks: number;
    /** Records whose sample key in the org is not the one the generator gave them. */
    readonly wrongKeys: number;
}

export interface VerifyReport {
    readonly rows: VerifyRow[];
    readonly ok: boolean;
    readonly problems: string[];
}

/**
 * Queries every loaded object and compares it with the generated records.
 * @param org the target org
 * @param dataset generated records
 * @param manifest reference Id to record Id
 * @param plan the plan, for reference fields
 * @param describes what the org has, so fields the user cannot see are skipped
 * @param concurrency queries at a time
 */
export async function verifyLoad(
    org: OrgInfo,
    dataset: Dataset,
    manifest: Manifest,
    plan: Plan,
    describes: ReadonlyMap<string, ObjectDescribe>,
    concurrency: number
): Promise<VerifyReport> {
    const problems: string[] = [];
    const since = new Date(Date.parse(manifest.startedAt) - 60_000).toISOString();
    const types = plan.objects.filter((object) => (dataset.byType.get(object.apiName) ?? []).length > 0);
    const rows = await pool(types, concurrency, async (object): Promise<VerifyRow> => {
        const records = dataset.byType.get(object.apiName) ?? [];
        const fields = object.fields
            .filter((field) => isReference(field) && field.referenceTo !== 'User')
            .map((field) => field.apiName)
            .filter((field) => describes.get(object.apiName)?.fields.get(field)?.createable === true);
        const keyField = sampleKeyField(object);
        const selected = keyField === undefined ? ['Id', ...fields] : ['Id', keyField, ...fields];
        const soql = `SELECT ${selected.join(', ')} FROM ${object.apiName} WHERE CreatedById = '${org.userId}' AND CreatedDate >= ${since}`;
        const inOrg = new Map((await query(org.alias, soql)).map((row) => [String(row['Id']), row]));
        let found = 0;
        let links = 0;
        let wrongLinks = 0;
        let wrongKeys = 0;
        for (const record of records) {
            const id = manifest.ids[record.ref];
            const row = id === undefined ? undefined : inOrg.get(id);
            if (row === undefined) {
                problems.push(`${record.ref} is missing from the org.`);
                continue;
            }
            found += 1;
            if (keyField !== undefined && row[keyField] !== record.values.get(keyField)) {
                wrongKeys += 1;
                problems.push(`${object.apiName} ${id}.${keyField} is ${String(row[keyField])}.`);
            }
            for (const field of fields) {
                const target = record.refs.get(field);
                const expected = target === undefined ? null : (manifest.ids[target] ?? 'missing');
                const actual = (row[field] as string | null | undefined) ?? null;
                if (expected !== null) {
                    links += 1;
                }
                if (expected !== actual) {
                    wrongLinks += 1;
                    problems.push(
                        `${object.apiName} ${id}.${field} is ${String(actual)}, expected ${String(expected)}.`
                    );
                }
            }
        }
        return { type: object.apiName, expected: records.length, found, links, wrongLinks, wrongKeys };
    });
    const ok = rows.every((row) => row.expected === row.found && row.wrongLinks === 0 && row.wrongKeys === 0);
    return { rows, ok, problems };
}

/** Counts per object as a plain text table. */
export function formatReport(report: VerifyReport): string {
    const width = Math.max(...report.rows.map((row) => row.type.length), 6);
    const lines = [`${'Object'.padEnd(width)}  Expected  In org  Links  Wrong  Bad keys`];
    const line = (name: string, values: readonly number[]): string =>
        [name.padEnd(width), ...values.map((value, index) => String(value).padStart([8, 6, 5, 5, 8][index] ?? 5))].join(
            '  '
        );
    for (const row of report.rows) {
        lines.push(line(row.type, [row.expected, row.found, row.links, row.wrongLinks, row.wrongKeys]));
    }
    const sum = (pick: (row: VerifyRow) => number): number => report.rows.reduce((total, row) => total + pick(row), 0);
    lines.push(
        line('Total', [
            sum((row) => row.expected),
            sum((row) => row.found),
            sum((row) => row.links),
            sum((row) => row.wrongLinks),
            sum((row) => row.wrongKeys)
        ])
    );
    return lines.join('\n');
}
