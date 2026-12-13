// A small seeded random number generator (mulberry32 over an FNV-1a hash of the seed text), so the
// same seed always gives the same data. The model generator's React fixtures and the sample data tool
// (tools/sample-data) share it. Each object and field gets its own stream, so a change to one field's
// rule does not reshuffle every other value.

export function fnv(text: string): number {
    let hash = 0x811c9dc5;
    for (const char of text) {
        hash ^= char.charCodeAt(0);
        hash = Math.imul(hash, 0x01000193) >>> 0;
    }
    return hash;
}

export class Random {
    private state: number;

    constructor(seed: string) {
        this.state = fnv(seed);
    }

    next(): number {
        this.state = (this.state + 0x6d2b79f5) >>> 0;
        let t = this.state;
        t = Math.imul(t ^ (t >>> 15), t | 1);
        t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
        return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    }

    /** A whole number from min to max, both included. */
    int(min: number, max: number): number {
        return min + Math.floor(this.next() * (max - min + 1));
    }

    chance(p: number): boolean {
        return this.next() < p;
    }

    pick<T>(items: readonly T[]): T {
        if (items.length === 0) {
            throw new Error('Cannot pick from an empty list.');
        }
        return items[Math.floor(this.next() * items.length)] as T;
    }

    weighted<T>(items: readonly T[], weights: readonly number[] | undefined): T {
        if (weights === undefined || weights.length !== items.length) {
            return this.pick(items);
        }
        const total = weights.reduce((sum, weight) => sum + weight, 0);
        let roll = this.next() * total;
        for (let index = 0; index < items.length; index += 1) {
            roll -= weights[index] ?? 0;
            if (roll < 0) {
                return items[index] as T;
            }
        }
        return this.pick(items);
    }
}

/** Hands out one random stream per key (object and field), all derived from one seed. */
export class Streams {
    private readonly streams = new Map<string, Random>();
    private readonly seed: string;

    constructor(seed: string) {
        this.seed = seed;
    }

    get(key: string): Random {
        let stream = this.streams.get(key);
        if (stream === undefined) {
            stream = new Random(`${this.seed}|${key}`);
            this.streams.set(key, stream);
        }
        return stream;
    }
}
