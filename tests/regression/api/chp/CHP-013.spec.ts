// Regression script for CHP-013 (API, through the Apex REST resources): Chapters service: who sees every chapter.
// Skeleton written by tools/generators/regression from the @card:CHP-013 scenarios in
// score/acceptance/chp.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('CHP-013 Chapters service: who sees every chapter', () => {
    test.fixme('Who sees every chapter follows the all-staff rule @card:CHP-013', { tag: '@api' }, async () => {
        // Tags: @card:CHP-013 @api @op:Chapters.listChapters @security
        // Given Portwood Settings has Chapters On checked
        // And Chapters "North Chapter", coordinated by "Kim Oduya", and "Lakeside Chapter", coordinated by someone else
        // And Kim is a Console user with the PW_Chapter_Coordinator permission set group only
        // And "Sam Diaz" is a Console user with the PW_Coordinator permission set group
        // When Kim and Sam each list chapters for this year
        // Then Kim's list has only "North Chapter"
        // And Sam's list has "North Chapter" and "Lakeside Chapter"
    });
});
