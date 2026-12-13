// Regression script for POR-002 (UI, through the screens): Turn on the volunteer portal.
// Skeleton written by tools/generators/regression from the @card:POR-002 scenarios in
// score/acceptance/por.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('POR-002 Turn on the volunteer portal', () => {
    test.fixme('The volunteer portal site is on and loads the portal app @card:POR-002', { tag: '@ui' }, async () => {
        // Tags: @card:POR-002 @ui @public
        // Given core and portal are deployed to a fresh scratch org
        // And the admin has turned on the "PW Volunteer Portal" site as the article says
        // When a visitor with no session opens the site's address
        //   """
        //   {{site}}/#/
        //   """
        // Then the page loads the PW_Portal app and shows the org name from Portwood Settings
        // And the page loads no script, style, font, or image from any host but the site's own
        // And the browser console shows no error
    });

    test.fixme("The portal scaffold uses the Console's UI kit @card:POR-002", { tag: '@ui' }, async () => {
        // Tags: @card:POR-002 @ui @public @a11y
        // Given the portal app is built with npm run build in its bundle folder
        // When the "portal is on" page renders at 320 px wide
        // Then its buttons and headings are the Console kit's components, themed with the portal tokens
        // And axe finds no WCAG 2.1 AA violations
    });
});
