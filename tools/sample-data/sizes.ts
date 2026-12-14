// How many records of each object each size makes. The plan's counts are the demo size; the other
// sizes scale from them, except objects the plan marks fixedCount, which keep the plan's count at
// every size.

import type { Plan } from './plan.ts';

export type Size = 'demo' | 'regression' | 'volume';

export const SIZES: readonly Size[] = ['demo', 'regression', 'volume'];

/** Objects at or above this demo count are activity records that grow with the org. */
const ACTIVITY_THRESHOLD = 20;

/** Demo counts that differ from the plan, so the demo reads as a small nonprofit. */
const DEMO_OVERRIDES: Readonly<Record<string, number>> = {
    Contact: 150,
    PW_Program__c: 6
};

/** Regression keeps every object but only a few of each, so a fresh org seeds fast. */
const REGRESSION_FACTOR = 0.2;
const REGRESSION_OVERRIDES: Readonly<Record<string, number>> = {
    Contact: 40
};

/** Volume aims for this many records in all, under the 200 MB scratch org data limit (2 KB a record). */
export const VOLUME_TARGET = 80_000;

function demoCount(apiName: string, planCount: number): number {
    return DEMO_OVERRIDES[apiName] ?? planCount;
}

/** Household accounts the plan's household rule adds for each person (about share / average size, plus 1 - share with solo). */
function householdAccountsPerPerson(plan: Plan): number {
    for (const object of plan.objects) {
        for (const field of object.fields) {
            if (field.rule.kind !== 'household') {
                continue;
            }
            const share = typeof field.rule['share'] === 'number' ? field.rule['share'] : 0;
            const size = Array.isArray(field.rule['size']) ? (field.rule['size'] as number[]) : [2, 4];
            const average = ((size[0] ?? 2) + (size[1] ?? size[0] ?? 2)) / 2;
            const together = average > 0 ? share / average : 0;
            // With solo, everyone not in a family household has an account of their own.
            return field.rule['solo'] === true ? together + Math.max(0, 1 - share) : together;
        }
    }
    return 0;
}

/**
 * Record counts per object for a size, before the story adds household accounts.
 * @param plan the sample-data plan
 * @param size demo, regression, or volume
 */
export function countsFor(plan: Plan, size: Size): Map<string, number> {
    const counts = new Map<string, number>();
    const fixedCount = new Set(plan.objects.filter((object) => object.fixedCount).map((object) => object.apiName));
    const demo = plan.objects.map((object) => ({
        apiName: object.apiName,
        count: object.fixedCount ? object.count : demoCount(object.apiName, object.count)
    }));
    const grows = (entry: { apiName: string; count: number }): boolean =>
        !fixedCount.has(entry.apiName) && entry.count >= ACTIVITY_THRESHOLD;
    if (size === 'demo') {
        for (const { apiName, count } of demo) {
            counts.set(apiName, count);
        }
        return counts;
    }
    if (size === 'regression') {
        for (const entry of demo) {
            const scaled = grows(entry) ? Math.ceil(entry.count * REGRESSION_FACTOR) : Math.min(entry.count, 3);
            const count = fixedCount.has(entry.apiName)
                ? entry.count
                : (REGRESSION_OVERRIDES[entry.apiName] ?? Math.max(1, scaled));
            counts.set(entry.apiName, count);
        }
        return counts;
    }
    const fixed = demo.filter((entry) => !grows(entry)).reduce((sum, entry) => sum + entry.count, 0);
    const growing = demo.filter(grows).reduce((sum, entry) => sum + entry.count, 0);
    // The household rule adds accounts as the contacts grow; leave room for them.
    const contacts = demo.find((entry) => entry.apiName === 'Contact')?.count ?? 0;
    const factor = (VOLUME_TARGET - fixed) / (growing + contacts * householdAccountsPerPerson(plan));
    for (const entry of demo) {
        counts.set(entry.apiName, grows(entry) ? Math.floor(entry.count * factor) : entry.count);
    }
    return counts;
}
