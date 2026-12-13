// Regression script for CON-001 (UI, through the screens): Find your way around the Console.
// Skeleton written by tools/generators/regression from the @card:CON-001 scenarios in
// score/acceptance/con.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('CON-001 Find your way around the Console', () => {
    test.fixme('A new screen folder shows up in the menu and at its route @card:CON-001', { tag: '@ui' }, async () => {
        // Tags: @card:CON-001 @ui
        // Given a screen folder "src/screens/sample-screen/" whose route.tsx gives the path "/sample", a menu section "Shifts", and a menu label key
        // And no shared route table or menu file names that screen
        // When a coordinator opens the Console
        // Then the menu lists the screen under "Shifts" with its label from the message catalog
        // And opening "{{org}}/lightning/n/PW_Console#/sample" shows the screen
        // And clicking the menu entry goes to "#/sample"
    });

    test.fixme('Every screen gets the same client from the provider @card:CON-001', { tag: '@ui' }, async () => {
        // Tags: @card:CON-001 @ui
        // Given two screen folders that each ask the provider for the Console client
        // When a coordinator opens the first screen and then the second
        // Then both screens receive the same client instance
        // And a call made through it is answered by the transport the provider was given: the generated mock transport in Vitest, the Apex REST transport in the org
        // And no screen builds its own client, picks its own transport, or writes a raw query
    });

    test.fixme('An unknown route shows the not-found page @card:CON-001', { tag: '@ui' }, async () => {
        // Tags: @card:CON-001 @ui
        // Given a coordinator has the Console open
        // When the coordinator opens "{{org}}/lightning/n/PW_Console#/no-such-screen"
        // Then the not-found page says the page was not found, in plain words from the message catalog
        // And it offers a link back to Home
        // And the menu still works
    });

    test.fixme("The Console in the org calls Portwood's live services @card:CON-001", { tag: '@ui' }, async () => {
        // Tags: @card:CON-001 @api @ui
        // Given a scratch org with Portwood deployed and a coordinator with the PW_Coordinator permission set group
        // When the coordinator opens "{{org}}/app/c__PW_Console#/"
        // Then the provider hands screens the client on the Apex REST transport, not the mock transport
        // And each call is a POST to "/services/apexrest/portwood/v1/console/<module>/<operation>" with the session's X-CSRF-Token header
        // And a POST to "/services/apexrest/portwood/v1/console/setup/noSuchOperation" answers 404 with label key "PW_Error_Not_Found", a plain message, and no technical detail
        // And no screen shows mock or sample answers
    });

    test.fixme('Home shows the tasks and the unfinished drafts @card:CON-001', { tag: '@ui' }, async () => {
        // Tags: @card:CON-001 @ui
        // Given a coordinator with the PW_Coordinator permission set group
        // And screen folders that put "Start a new program" and "Create an event" in the menu
        // When the coordinator opens Home at "{{org}}/app/c__PW_Console#/"
        // Then Home shows a blue button for each task in the menu, with words and an icon
        // And Home lists the coordinator's unfinished drafts, or says there are none
        // And neither Home nor the menu shows the Movement 0 demo wizard
        // And "{{org}}/app/c__PW_Console#/demo/new-shift-schedule" still opens the demo for the CON-000 script
    });

    test.fixme('The Console shell works by keyboard alone @card:CON-001', { tag: '@ui' }, async () => {
        // Tags: @card:CON-001 @ui @a11y
        // Given a coordinator has the Console open
        // When the coordinator moves through the menu, opens a screen, and opens Help using only the keyboard
        // Then every control is reachable with visible focus
        // And axe finds no WCAG 2.1 AA violations
        // And every menu item has words and an icon, not an icon alone
    });
});
