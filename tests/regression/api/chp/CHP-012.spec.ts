// Regression script for CHP-012 (API, through the Apex REST resources): Chapters sharing: share setup records with all staff.
// Skeleton written by tools/generators/regression from the @card:CHP-012 scenarios in
// score/acceptance/chp.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('CHP-012 Chapters sharing: share setup records with all staff', () => {
    test.fixme(
        'Any coordinator can change a waiver template another coordinator made @card:CHP-012',
        { tag: '@api' },
        async () => {
            // Tags: @card:CHP-012 @api @op:Chapters.shareChapterRecords @system
            // Given coordinators "Kim Diaz" and "Lee Park", both in PW_All_Staff, and a Chapter Coordinator "Nia Hall"
            // And "Kim Diaz" made the waiver template "Youth Waiver", and the queued sharing job ran
            // When "Lee Park" edits its text
            // Then the template is saved
            // And "Nia Hall" can read it but cannot change it
        }
    );

    test.fixme('Save 200 tags and they are shared in one queued job @card:CHP-012', { tag: '@api' }, async () => {
        // Tags: @card:CHP-012 @api @op:Chapters.queueSharing @bulk
        // Given a coordinator who adds 200 tags in one call
        // Then one PW_ChapterSharingQueue job is queued for them
        // And when it runs, each tag has a PW_All_Staff share
    });
});
