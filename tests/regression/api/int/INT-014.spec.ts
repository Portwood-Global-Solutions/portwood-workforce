// Regression script for INT-014 (API, through the Apex REST resources): Intake: the same database work for known and unknown emails, and staff can see new applicants.
// Skeleton written by tools/generators/regression from the @card:INT-014 scenarios in
// score/acceptance/int.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('INT-014 Intake: the same database work for known and unknown emails, and staff can see new applicants', () => {
    test.fixme(
        'Known and unknown emails cost the public form the same work @card:INT-014',
        { tag: '@api' },
        async () => {
            // Tags: @card:INT-014 @api @guest @security
            // Given Make Households is on
            // And a Contact "Ava Reed" with email "ava.reed@example.org"
            // When the site guest applies once as Ava and once as "New Person" with email "new.person@example.org"
            // Then both submissions make the same number of queries, DML statements, and DML rows
            // And Ava's application has an As sent answer with the name and phone typed, and her Contact is unchanged
            // And New Person gets a household Account from the follow-up, not in the guest's transaction
        }
    );

    test.fixme(
        'A coordinator can open a person who applied on the Apply page @card:INT-014',
        { tag: '@api' },
        async () => {
            // Tags: @card:INT-014 @api
            // Given "Casey Coordinator" holds Portwood Coordinator
            // When the site guest applies as "New Person" and the follow-up has run
            // Then Casey can open New Person's Contact from the review queue, and the queue shows the name
        }
    );
});
