// Regression script for CHP-011 (API, through the Apex REST resources): Chapters sharing: share the other records staff change.
// Skeleton written by tools/generators/regression from the @card:CHP-011 scenarios in
// score/acceptance/chp.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('CHP-011 Chapters sharing: share the other records staff change', () => {
    test.fixme(
        'Any coordinator can change an intake form another coordinator made @card:CHP-011',
        { tag: '@api' },
        async () => {
            // Tags: @card:CHP-011 @api @op:Chapters.shareChapterRecords @system
            // Given coordinators "Kim Diaz" and "Lee Park", both in PW_All_Staff
            // And "Kim Diaz" made the intake form "Food Bank Volunteers", and the queued sharing job ran
            // When "Lee Park" renames it "Food Bank Helpers"
            // Then the form is saved with the new name
        }
    );

    test.fixme(
        "A Chapter Coordinator reads the staff notes of their own chapter's volunteers @card:CHP-011",
        { tag: '@api' },
        async () => {
            // Tags: @card:CHP-011 @api @op:Chapters.shareChapterRecords @system @security
            // Given Chapters is on, and "Nia Hall" the Chapter Coordinator of North
            // And a coordinator wrote a staff note on "Ana Ruiz" of North and one on "Ben Cole" of South
            // When the sharing job has run and "Nia Hall" opens the notes
            // Then she reads Ana's note and not Ben's
        }
    );

    test.fixme(
        'A coordinator decides a swap a volunteer asked for in the portal @card:CHP-011',
        { tag: '@api' },
        async () => {
            // Tags: @card:CHP-011 @api @op:Chapters.shareChapterRecords @system
            // Given "Ana Ruiz" offered her Saturday booking for a swap in the portal
            // When the queued sharing job has run and a coordinator approves the swap
            // Then the swap is saved as approved
        }
    );

    test.fixme(
        'Save 200 Volunteer Skills and they are shared in one queued job @card:CHP-011',
        { tag: '@api' },
        async () => {
            // Tags: @card:CHP-011 @api @op:Chapters.queueSharing @bulk
            // Given 200 volunteers who each add a skill in one import
            // Then one PW_ChapterSharingQueue job is queued for the 200 Volunteer Skills
            // And when it runs, each has a share with its Person's chapter group or PW_All_Staff
        }
    );
});
