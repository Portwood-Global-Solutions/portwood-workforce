// How many records of each object each size makes. The plan's counts are the demo size; the other
// sizes scale from them.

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

/**
 * Record counts per object for a size, before the story adds household accounts.
 * @param plan the sample-data plan
 * @param size demo, regression, or volume
 */
export function countsFor(plan: Plan, size: Size): Map<string, number> {
    const counts = new Map<string, number>();
    const demo = plan.objects.map((object) => ({
        apiName: object.apiName,
        count: demoCount(object.apiName, object.count)
    }));
    if (size === 'demo') {
        for (const { apiName, count } of demo) {
            counts.set(apiName, count);
        }
        return counts;
    }
    if (size === 'regression') {
        for (const { apiName, count } of demo) {
            const scaled = count >= ACTIVITY_THRESHOLD ? Math.ceil(count * REGRESSION_FACTOR) : Math.min(count, 3);
            counts.set(apiName, REGRESSION_OVERRIDES[apiName] ?? Math.max(1, scaled));
        }
        return counts;
    }
    const fixed = demo.filter((entry) => entry.count < ACTIVITY_THRESHOLD).reduce((sum, entry) => sum + entry.count, 0);
    const growing = demo
        .filter((entry) => entry.count >= ACTIVITY_THRESHOLD)
        .reduce((sum, entry) => sum + entry.count, 0);
    // Households add about one account for every eight contacts; leave room for them.
    const contacts = demo.find((entry) => entry.apiName === 'Contact')?.count ?? 0;
    const factor = (VOLUME_TARGET - fixed) / (growing + contacts / 8);
    for (const { apiName, count } of demo) {
        counts.set(apiName, count >= ACTIVITY_THRESHOLD ? Math.floor(count * factor) : count);
    }
    return counts;
}
