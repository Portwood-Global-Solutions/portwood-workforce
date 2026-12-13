// Runs Salesforce CLI commands. Every org call in this tool goes through `sf`; nothing here opens a
// network connection of its own.

import { spawn } from 'node:child_process';

export interface SfResult {
    /** 0 when the command worked. */
    readonly status: number;
    readonly result: unknown;
    readonly message: string;
    readonly name: string;
    /** The raw JSON the command printed, for error data such as record-level failures. */
    readonly raw: Record<string, unknown>;
}

export class SfError extends Error {
    readonly result: SfResult;

    constructor(command: string, result: SfResult) {
        super(`sf ${command} failed: ${result.message || result.name || 'no message'}`);
        this.result = result;
    }
}

const ENV = {
    ...process.env,
    SF_SKIP_NEW_VERSION_CHECK: 'true',
    SF_AUTOUPDATE_DISABLE: 'true',
    SF_DISABLE_AUTOUPDATE: 'true'
};

function parse(stdout: string): Record<string, unknown> {
    const start = stdout.indexOf('{');
    if (start < 0) {
        return {};
    }
    try {
        return JSON.parse(stdout.slice(start)) as Record<string, unknown>;
    } catch {
        return {};
    }
}

/**
 * Runs `sf <args> --json` and returns its parsed output. Never throws for a failed command.
 * @param args command and flags, without --json
 */
export function runSf(args: readonly string[]): Promise<SfResult> {
    return new Promise((resolve) => {
        const child = spawn('sf', [...args, '--json'], { env: ENV, stdio: ['ignore', 'pipe', 'pipe'] });
        const out: Buffer[] = [];
        const err: Buffer[] = [];
        child.stdout.on('data', (chunk: Buffer) => out.push(chunk));
        child.stderr.on('data', (chunk: Buffer) => err.push(chunk));
        child.on('error', (error) => {
            resolve({ status: 1, result: undefined, message: error.message, name: 'SpawnError', raw: {} });
        });
        child.on('close', (code) => {
            const raw = parse(Buffer.concat(out).toString('utf8'));
            const status = typeof raw['status'] === 'number' ? raw['status'] : (code ?? 1);
            const stderr = Buffer.concat(err).toString('utf8').trim();
            resolve({
                status,
                result: raw['result'],
                message: typeof raw['message'] === 'string' ? raw['message'] : status === 0 ? '' : stderr,
                name: typeof raw['name'] === 'string' ? raw['name'] : '',
                raw
            });
        });
    });
}

/**
 * Runs `sf <args> --json` and returns `result`, or throws SfError.
 * @param args command and flags, without --json
 */
export async function sf(args: readonly string[]): Promise<unknown> {
    const result = await runSf(args);
    if (result.status !== 0) {
        throw new SfError(args.slice(0, 3).join(' '), result);
    }
    return result.result;
}

/** Runs a SOQL query through `sf data query` and returns its records. */
export async function query(org: string, soql: string): Promise<Record<string, unknown>[]> {
    const result = (await sf(['data', 'query', '--query', soql, '--target-org', org])) as {
        records?: Record<string, unknown>[];
    };
    return result.records ?? [];
}

/** Runs async jobs with at most `limit` at a time, in order, and returns their results in order. */
export async function pool<T, R>(items: readonly T[], limit: number, job: (item: T) => Promise<R>): Promise<R[]> {
    const results: R[] = new Array<R>(items.length);
    let next = 0;
    const worker = async (): Promise<void> => {
        while (next < items.length) {
            const index = next;
            next += 1;
            results[index] = await job(items[index] as T);
        }
    };
    await Promise.all(Array.from({ length: Math.min(limit, items.length) }, worker));
    return results;
}
