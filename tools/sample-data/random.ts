// The seeded random number generator lives with the model generator, which makes the React fixtures
// from the same rules; the sample data tool uses the same one.
export { Random, Streams, fnv } from '../generators/model/random.ts';
