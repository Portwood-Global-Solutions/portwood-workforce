// The manifest is the tool's record of what it put in an org: every record Id it created, by
// reference Id, plus the trigger bypass it turned on. --reset deletes exactly these Ids, so nothing
// else in the org is touched. It is saved after every request, so a run that stops halfway can
// still be reset.

import { existsSync, mkdirSync, readFileSync, renameSync, rmSync, writeFileSync } from 'node:fs';
import { homedir, tmpdir } from 'node:os';
import { join } from 'node:path';
import type { Size } from './sizes.ts';

export interface BypassState {
    /** The PW_Trigger_Setting__c record the loader changed. */
    readonly settingId: string;
    /** True when the loader created the setting record (it deletes it afterward). */
    readonly created: boolean;
    /** PW_Skip_All__c before the load. */
    readonly previous: boolean;
}

export interface Manifest {
    readonly version: 1;
    readonly orgId: string;
    readonly size: Size;
    readonly seed: string;
    readonly today: string;
    readonly timeZone: string;
    readonly startedAt: string;
    finishedAt?: string;
    /** Reference Id to the record Id the org gave it. */
    readonly ids: Record<string, string>;
    bypass?: BypassState;
}

/** Where manifests live: PW_SAMPLE_DATA_HOME, or a folder in the home directory, outside git. */
export function stateHome(): string {
    return process.env['PW_SAMPLE_DATA_HOME'] ?? join(homedir(), '.portwood', 'sample-data');
}

/** Where generated files go by default: the system temp folder, outside git. */
export function defaultOutHome(): string {
    return join(tmpdir(), 'portwood-sample-data');
}

export function manifestPath(orgId: string): string {
    return join(stateHome(), 'manifests', `${orgId}.json`);
}

export function readManifest(orgId: string): Manifest | undefined {
    const path = manifestPath(orgId);
    if (!existsSync(path)) {
        return undefined;
    }
    return JSON.parse(readFileSync(path, 'utf8')) as Manifest;
}

export function saveManifest(manifest: Manifest): void {
    const path = manifestPath(manifest.orgId);
    mkdirSync(join(stateHome(), 'manifests'), { recursive: true });
    const temp = `${path}.tmp`;
    writeFileSync(temp, JSON.stringify(manifest));
    renameSync(temp, path);
}

export function removeManifest(orgId: string): void {
    rmSync(manifestPath(orgId), { force: true });
}

/** The object API name in a reference Id such as `PW_Shift__cRef12`. */
export function typeOfRef(ref: string): string {
    return ref.replace(/Ref\d+$/, '');
}

/** Record Ids in a manifest, by object. */
export function idsByType(manifest: Manifest): Map<string, string[]> {
    const result = new Map<string, string[]>();
    for (const [ref, id] of Object.entries(manifest.ids)) {
        const type = typeOfRef(ref);
        const list = result.get(type) ?? [];
        list.push(id);
        result.set(type, list);
    }
    return result;
}
