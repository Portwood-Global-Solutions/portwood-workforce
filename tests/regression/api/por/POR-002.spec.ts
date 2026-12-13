// Regression script for POR-002 (API, through the Apex REST resources): Turn on the volunteer portal.
// Skeleton written by tools/generators/regression from the @card:POR-002 scenarios in
// score/acceptance/por.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('POR-002 Turn on the volunteer portal', () => {
    test.fixme(
        'The portal site answers an unknown guest operation with a plain 404 @card:POR-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:POR-002 @api @public @security
            // Given core and portal are deployed to a fresh scratch org and the site is on
            // When a visitor with no session posts an empty JSON body to the site's Apex REST path portwood/v1/setup/noSuchOperation
            // Then the answer is HTTP 404 with labelKey "PW_Error_Not_Found" and no stack trace or class name
            // And the answer has Cache-Control "no-store"
        }
    );
});
