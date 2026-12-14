// Regression script for POR-004 (UI, through the screens): Portal shell: help on every page, and the design checks.
// Skeleton written by tools/generators/regression from the @card:POR-004 scenarios in
// score/acceptance/por.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('POR-004 Portal shell: help on every page, and the design checks', () => {
    test.fixme('Every portal page has help that opens its article @card:POR-004', { tag: '@ui' }, async () => {
        // Tags: @card:POR-004 @ui
        // Given the volunteer portal with its routes
        // When anyone opens a portal page that names an article and clicks Help
        // Then that article opens from the portal's help index, at the step the page names
        // And the help index lists only articles for volunteers
    });

    test.fixme(
        'Portal pages pass the layout check at desktop and phone widths @card:POR-004',
        { tag: '@ui' },
        async () => {
            // Tags: @card:POR-004 @ui @a11y
            // Given the volunteer portal with its routes
            // When npm run check:layout runs for the portal
            // Then no portal route scrolls sideways at 1400px or 390px wide
            // And axe finds no WCAG 2.1 AA violations on any route
        }
    );
});
