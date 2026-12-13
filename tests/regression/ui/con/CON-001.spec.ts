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
        // Tags: @card:CON-001 @ui @op:Insights.getHomeTodos
        // Given two screen folders that each ask the provider for the Console client
        // And the Console runs on the generated mock transport
        // When a coordinator opens the first screen and then the second
        // Then both screens receive the same client instance
        // And a call made through it, such as Insights.getHomeTodos, is answered by the mock transport
        // And no screen builds its own client or writes a raw query
    });

    test.fixme('An unknown route shows the not-found page @card:CON-001', { tag: '@ui' }, async () => {
        // Tags: @card:CON-001 @ui
        // Given a coordinator has the Console open
        // When the coordinator opens "{{org}}/lightning/n/PW_Console#/no-such-screen"
        // Then the not-found page says the page was not found, in plain words from the message catalog
        // And it offers a link back to Home
        // And the menu still works
    });

    test.fixme('Home shows what needs doing today @card:CON-001', { tag: '@ui' }, async () => {
        // Tags: @card:CON-001 @api @ui @op:Insights.getHomeTodos
        // Given 3 Submitted Applications, 4 Pending Time Entries, and a Shift tomorrow with 2 Open Spots
        // And a coordinator with the PW_Coordinator permission set group
        // When the coordinator opens Home in the Console
        // Then Home lists a to-do for each kind with its count, in priority order
        // And each to-do's blue button goes to the route the answer gives
        // And the call stays within 9 SOQL queries and 0 DML statements
    });

    test.fixme('A Home list of 200 to-dos stays usable @card:CON-001', { tag: '@ui' }, async () => {
        // Tags: @card:CON-001 @ui @op:Insights.getHomeTodos @bulk
        // Given the mock transport answers getHomeTodos with 200 to-dos
        // When a coordinator opens Home
        // Then the list is paged and sorted by priority
        // And every to-do can be reached by keyboard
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
