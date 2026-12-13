// Regression script for SET-007 (API, through the Apex REST resources): Sample data loader: the plan as a static resource.
// Skeleton written by tools/generators/regression from the @card:SET-007 scenarios in
// score/acceptance/set.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('SET-007 Sample data loader: the plan as a static resource', () => {
    test.fixme('The sample-data plan ships inside the package @card:SET-007', { tag: '@api' }, async () => {
        // Tags: @card:SET-007 @api
        // Given the model generator has run
        // Then the static resource PW_SampleDataPlan holds the same objects, counts, and rules as score/model/generated/sample-data-plan.json, and the word lists the rules draw from
        // And running the generator again changes nothing
        // And loading sample data in an org makes no outside connection
    });

    test.fixme('The plan reader gives the objects parents first @card:SET-007', { tag: '@api' }, async () => {
        // Tags: @card:SET-007 @api
        // Given an admin
        // When PW_SampleDataPlanReader reads PW_SampleDataPlan
        // Then every object comes after the objects its parent rules point to
        // And each object has its plan count and a rule for each field the plan fills
        // And reading the plan uses at most 1 SOQL query and 2000 ms of CPU
    });
});
