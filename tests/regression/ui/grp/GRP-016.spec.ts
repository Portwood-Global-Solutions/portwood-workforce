// Regression script for GRP-016 (UI, through the screens): Group members card: start each pick fresh, say what the card does, and ship its Spanish.
// Skeleton written by tools/generators/regression from the @card:GRP-016 scenarios in
// score/acceptance/grp.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('GRP-016 Group members card: start each pick fresh, say what the card does, and ship its Spanish', () => {
    test.fixme('After a save the Person picker starts empty @card:GRP-016', { tag: '@ui' }, async () => {
        // Tags: @card:GRP-016 @ui
        // Given Casey Coordinator is on the Group page of "Saturday Crew"
        // When Casey picks "Ana Ruiz" as a Member, presses Add to list, then Save
        // Then Ana is in the members list, the Person picker is empty, and Part is Member
        // And the card's first line says how to add people and how to take them out
    });

    test.fixme('The members card speaks Spanish to a Spanish speaker @card:GRP-016', { tag: '@ui' }, async () => {
        // Tags: @card:GRP-016 @ui
        // Given a coordinator whose language is Spanish opens the Group page of "Saturday Crew"
        // Then the members card shows its words in Spanish, Take out included
    });
});
