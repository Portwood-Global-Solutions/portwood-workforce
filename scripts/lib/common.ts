// Shared helpers for the CI and scratch org pool scripts. Runs with plain `node`.

import { spawnSync } from 'node:child_process';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

export const REPO_ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '../..');

/** Package folders from sfdx-project.json. Git does not keep empty folders, so CI creates them. */
export const PACKAGE_DIRS = [
    'force-app/core',
    'force-app/portal',
    'force-app/docgen-bridge',
    'force-app/email-connectors'
];

export type Args = Record<string, string | boolean>;

/**
 * Reads `--name value` and `--flag` arguments.
 * @param argv process.argv.slice(2)
 */
export function readArgs(argv: string[]): Args {
    const args: Args = {};
    for (let i = 0; i < argv.length; i++) {
        const token = argv[i];
        if (!token.startsWith('--')) {
            continue;
        }
        const name = token.slice(2);
        const next = argv[i + 1];
        if (next !== undefined && !next.startsWith('--')) {
            args[name] = next;
            i++;
        } else {
            args[name] = true;
        }
    }
    return args;
}

export function stringArg(args: Args, name: string, fallback?: string): string | undefined {
    const value = args[name];
    return typeof value === 'string' ? value : fallback;
}

export function fail(message: string): never {
    process.stderr.write(`${message}\n`);
    process.exit(1);
}

export interface SfResult<T> {
    status: number;
    result: T | undefined;
    message: string;
}

/**
 * Runs an sf CLI command with --json and returns its parsed result. Never throws on a
 * non-zero exit; callers decide.
 */
export function sf<T>(args: string[], options: { cwd?: string } = {}): SfResult<T> {
    const run = spawnSync('sf', [...args, '--json'], {
        cwd: options.cwd ?? REPO_ROOT,
        encoding: 'utf8',
        maxBuffer: 256 * 1024 * 1024,
        env: { ...process.env, SF_DISABLE_AUTOUPDATE: 'true', SF_AUTOUPDATE_DISABLE: 'true', FORCE_COLOR: '0' }
    });
    if (run.error) {
        return { status: 1, result: undefined, message: run.error.message };
    }
    const text = run.stdout ?? '';
    const start = text.indexOf('{');
    try {
        const parsed = JSON.parse(start >= 0 ? text.slice(start) : text) as {
            status?: number;
            result?: T;
            message?: string;
        };
        return {
            status: run.status ?? parsed.status ?? 1,
            result: parsed.result,
            message: parsed.message ?? ''
        };
    } catch {
        return { status: run.status ?? 1, result: undefined, message: `${text}\n${run.stderr ?? ''}`.trim() };
    }
}

/** Runs git and returns trimmed stdout, or fails with its error. */
export function git(args: string[]): string {
    const run = spawnSync('git', args, { cwd: REPO_ROOT, encoding: 'utf8' });
    if (run.status !== 0) {
        fail(`git ${args.join(' ')} failed: ${run.stderr}`);
    }
    return run.stdout.trim();
}

/**
 * Files changed between a base ref and HEAD (three-dot: since the merge base).
 * @param base git ref or SHA
 */
export function changedFiles(base: string, head = 'HEAD'): string[] {
    const output = git(['diff', '--name-only', '--diff-filter=ACMRT', `${base}...${head}`]);
    return output ? output.split('\n') : [];
}

/** Converts a repo glob (`**`, `*`, `?`) to a regular expression. */
export function globToRegExp(glob: string): RegExp {
    let pattern = '';
    for (let i = 0; i < glob.length; i++) {
        const char = glob[i];
        if (char === '*' && glob[i + 1] === '*') {
            const slash = glob[i + 2] === '/';
            pattern += slash ? '(?:.*/)?' : '.*';
            i += slash ? 2 : 1;
        } else if (char === '*') {
            pattern += '[^/]*';
        } else if (char === '?') {
            pattern += '[^/]';
        } else {
            pattern += /[.+^${}()|[\]\\]/.test(char) ? `\\${char}` : char;
        }
    }
    return new RegExp(`^${pattern}$`);
}
