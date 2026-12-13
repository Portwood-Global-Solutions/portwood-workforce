// Regression script for CHP-002 (UI, through the screens): Set up chapters.
// Skeleton written by tools/generators/regression from the @card:CHP-002 scenarios in
// score/acceptance/chp.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('CHP-002 Set up chapters', () => {
    test.fixme('An admin adds a chapter and assigns two programs @card:CHP-002', { tag: '@ui' }, async () => {
        // Tags: @card:CHP-002 @api @ui @op:Chapters.saveChapter @op:Chapters.assignToChapter
        // Given an admin in the Console
        // And Portwood Settings has Chapters On checked
        // And an active user "Casey Nguyen" with the ChapterCoordinator permission set group
        // And Programs "Youth Tutoring" and "Food Bank" in no chapter
        // When the admin opens Chapters, clicks New Chapter, names it "River City Chapter", picks Casey as coordinator, assigns both programs, and clicks Publish on the review step
        // Then a Chapter "River City Chapter" with Chapter Coordinator Casey exists
        // And both Programs have Chapter "River City Chapter"
        // And the Chapters list shows "River City Chapter" with 2 programs
    });

    test.fixme('A chapter coordinator sees only their chapter @card:CHP-002', { tag: '@ui' }, async () => {
        // Tags: @card:CHP-002 @api @ui @op:Chapters.listChapters @security
        // Given Chapters "River City Chapter", coordinated by "Casey Nguyen", and "North Chapter", coordinated by someone else
        // And Casey is a Console user with the ChapterCoordinator permission set group only
        // And the org's Contact org-wide default is Private, as the Chapters step of Set up Portwood asks
        // And each chapter has 3 volunteers
        // When Casey opens Chapters
        // Then the list shows "River City Chapter" with 3 volunteers
        // And "North Chapter" is not on the list
        // And none of North Chapter's volunteers can be opened by Casey
    });

    test.fixme('Moving a program to a chapter shares it with that chapter @card:CHP-002', { tag: '@ui' }, async () => {
        // Tags: @card:CHP-002 @api @ui @op:Chapters.assignToChapter @security
        // Given an admin in the Console
        // And a Chapter "River City Chapter" coordinated by "Casey Nguyen"
        // And a Program "Youth Tutoring" in "North Chapter", which Casey cannot edit
        // When the admin assigns "Youth Tutoring" to "River City Chapter" on the Chapters screen
        // Then the Program has Chapter "River City Chapter"
        // And Casey can now open and edit "Youth Tutoring"
    });

    test.fixme('The chapters screen explains an inactive coordinator @card:CHP-002', { tag: '@ui' }, async () => {
        // Tags: @card:CHP-002 @api @ui @op:Chapters.saveChapter @negative
        // Given an admin in the Console
        // And a user "Dana Brooks" who is inactive
        // When the admin makes a new chapter with Dana as coordinator and clicks the blue button
        // Then the step shows the message for "PW_Error_Chp_Not_Coordinator_User" in plain words
        // And no Chapter is created
    });

    test.fixme('The chapters screen works by keyboard alone @card:CHP-002', { tag: '@ui' }, async () => {
        // Tags: @card:CHP-002 @ui @a11y
        // Given an admin in the Console with 200 Chapters made by the factory
        // When the admin makes a chapter and assigns a program using only the keyboard
        // Then every control is reached with Tab and shows a visible focus ring
        // And the list of 200 chapters is paged and sortable
        // And axe finds no WCAG 2.1 AA violations
    });
});
