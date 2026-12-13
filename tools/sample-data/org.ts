// Facts about the target org that the loader needs: who is loading, which kind of org it is, and
// which fields the loading user can set.

import { pool, query, sf } from './sf.ts';

export const API_VERSION = 'v67.0';

export interface OrgInfo {
    readonly alias: string;
    readonly orgId: string;
    readonly userId: string;
    readonly timeZone: string;
    readonly isScratch: boolean;
    readonly isSandbox: boolean;
}

export interface FieldDescribe {
    readonly name: string;
    readonly createable: boolean;
    readonly updateable: boolean;
    readonly nillable: boolean;
    readonly defaultedOnCreate: boolean;
    readonly type: string;
    readonly picklistValues: readonly { value: string; active: boolean }[];
    readonly restrictedPicklist: boolean;
}

export interface ObjectDescribe {
    readonly name: string;
    readonly createable: boolean;
    readonly deletable: boolean;
    readonly fields: Map<string, FieldDescribe>;
}

/**
 * Reads the org Id, the loading user, and whether the org is a scratch org or sandbox.
 * @param alias the org alias or username
 */
export async function orgInfo(alias: string): Promise<OrgInfo> {
    const display = (await sf(['org', 'display', '--target-org', alias])) as { id?: string; username?: string };
    const username = display.username ?? '';
    const [users, orgs] = await Promise.all([
        query(alias, `SELECT Id, TimeZoneSidKey FROM User WHERE Username = '${username.replace(/'/g, "\\'")}'`),
        query(alias, 'SELECT Id, IsSandbox, TrialExpirationDate FROM Organization')
    ]);
    const user = users[0];
    const org = orgs[0];
    if (user === undefined || org === undefined) {
        throw new Error(`Could not read the user and org for ${alias}.`);
    }
    const isSandbox = org['IsSandbox'] === true;
    return {
        alias,
        orgId: String(org['Id']),
        userId: String(user['Id']),
        timeZone: String(user['TimeZoneSidKey'] ?? 'America/Chicago'),
        isSandbox,
        isScratch: !isSandbox && org['TrialExpirationDate'] !== null && org['TrialExpirationDate'] !== undefined
    };
}

interface BatchResponse {
    statusCode?: number;
    body?: { results?: { statusCode: number; result: unknown }[] };
}

function readDescribe(name: string, raw: unknown): ObjectDescribe | undefined {
    if (typeof raw !== 'object' || raw === null || !('fields' in raw)) {
        return undefined;
    }
    const body = raw as {
        createable?: boolean;
        deletable?: boolean;
        fields: {
            name: string;
            createable: boolean;
            updateable: boolean;
            nillable: boolean;
            defaultedOnCreate: boolean;
            type: string;
            restrictedPicklist?: boolean;
            picklistValues?: { value: string; active: boolean }[];
        }[];
    };
    const fields = new Map<string, FieldDescribe>();
    for (const field of body.fields) {
        fields.set(field.name, {
            name: field.name,
            createable: field.createable,
            updateable: field.updateable,
            nillable: field.nillable,
            defaultedOnCreate: field.defaultedOnCreate,
            type: field.type,
            picklistValues: field.picklistValues ?? [],
            restrictedPicklist: field.restrictedPicklist === true
        });
    }
    return { name, createable: body.createable === true, deletable: body.deletable === true, fields };
}

/**
 * Describes objects as the loading user, 25 to a request. Objects the org does not have are left out.
 * @param alias the org alias or username
 * @param names object API names
 * @param writeBody saves a request body to a file and returns its path
 */
export async function describeObjects(
    alias: string,
    names: readonly string[],
    writeBody: (index: number, body: string) => string
): Promise<Map<string, ObjectDescribe>> {
    const batches: string[][] = [];
    for (let start = 0; start < names.length; start += 25) {
        batches.push(names.slice(start, start + 25));
    }
    const described = new Map<string, ObjectDescribe>();
    await pool(batches, 4, async (batch) => {
        const body = JSON.stringify({
            batchRequests: batch.map((name) => ({ method: 'GET', url: `${API_VERSION}/sobjects/${name}/describe` }))
        });
        const file = writeBody(batches.indexOf(batch), body);
        const response = (await sf([
            'api',
            'request',
            'rest',
            `/services/data/${API_VERSION}/composite/batch`,
            '--method',
            'POST',
            '--body',
            `@${file}`,
            '--target-org',
            alias
        ])) as BatchResponse;
        const results = response.body?.results ?? [];
        batch.forEach((name, index) => {
            const entry = results[index];
            const describe = entry?.statusCode === 200 ? readDescribe(name, entry.result) : undefined;
            if (describe !== undefined) {
                described.set(name, describe);
            }
        });
    });
    return described;
}
