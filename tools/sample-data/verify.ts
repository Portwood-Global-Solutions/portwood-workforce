// Checks a load: every record is in the org, and every reference field holds the Id of the record the
// generator meant (so nothing points at the wrong parent or at nothing).

import type { Dataset } from './generate.ts';
import type { Manifest } from './manifest.ts';
import type { ObjectDescribe, OrgInfo } from './org.ts';
import type { Plan } from './plan.ts';
import { isReference } from './plan.ts';
import { pool, query } from './sf.ts';

export interface VerifyRow {
    readonly type: string;
    readonly expected: number;
    readonly found: number;
    readonly links: number;
    readonly wrongLinks: number;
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
        const soql = `SELECT ${['Id', ...fields].join(', ')} FROM ${object.apiName} WHERE CreatedById = '${org.userId}' AND CreatedDate >= ${since}`;
        const inOrg = new Map((await query(org.alias, soql)).map((row) => [String(row['Id']), row]));
        let found = 0;
        let links = 0;
        let wrongLinks = 0;
        for (const record of records) {
            const id = manifest.ids[record.ref];
            const row = id === undefined ? undefined : inOrg.get(id);
            if (row === undefined) {
                problems.push(`${record.ref} is missing from the org.`);
                continue;
            }
            found += 1;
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
        return { type: object.apiName, expected: records.length, found, links, wrongLinks };
    });
    const ok = rows.every((row) => row.expected === row.found && row.wrongLinks === 0);
    return { rows, ok, problems };
}

/** Counts per object as a plain text table. */
export function formatReport(report: VerifyReport): string {
    const width = Math.max(...report.rows.map((row) => row.type.length), 6);
    const lines = [`${'Object'.padEnd(width)}  Expected  In org  Links  Wrong`];
    for (const row of report.rows) {
        lines.push(
            `${row.type.padEnd(width)}  ${String(row.expected).padStart(8)}  ${String(row.found).padStart(6)}  ${String(row.links).padStart(5)}  ${String(row.wrongLinks).padStart(5)}`
        );
    }
    const expected = report.rows.reduce((sum, row) => sum + row.expected, 0);
    const found = report.rows.reduce((sum, row) => sum + row.found, 0);
    const links = report.rows.reduce((sum, row) => sum + row.links, 0);
    const wrong = report.rows.reduce((sum, row) => sum + row.wrongLinks, 0);
    lines.push(
        `${'Total'.padEnd(width)}  ${String(expected).padStart(8)}  ${String(found).padStart(6)}  ${String(links).padStart(5)}  ${String(wrong).padStart(5)}`
    );
    return lines.join('\n');
}
