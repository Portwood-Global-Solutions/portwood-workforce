// Regression script for CHP-010 (API, through the Apex REST resources): Chapters sharing: share screening and training records with staff.
// Skeleton written by tools/generators/regression from the @card:CHP-010 scenarios in
// score/acceptance/chp.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('CHP-010 Chapters sharing: share screening and training records with staff', () => {
    test.fixme(
        'A safety officer decides a step on Screening Progress a coordinator made @card:CHP-010',
        { tag: '@api' },
        async () => {
            // Tags: @card:CHP-010 @api @op:Chapters.shareChapterRecords @system
            // Given Chapters is off, a coordinator "Kim Diaz", and a safety officer "Sam Ortiz", both in PW_All_Staff
            // And "Kim Diaz" put "Ana Ruiz" on "Mentor Screening", and the queued sharing job ran
            //   """
            //   Screening Progress = PW_Volunteer_Screening__c, reason PW_All_Staff__c
            //   """
            // When "Sam Ortiz" passes Ana's "Background check" step
            // Then the step is Passed, though "Kim Diaz" owns the record
        }
    );

    test.fixme(
        'A Chapter Coordinator sees the screenings of their own chapter only @card:CHP-010',
        { tag: '@api' },
        async () => {
            // Tags: @card:CHP-010 @api @op:Chapters.shareChapterRecords @system @security
            // Given Chapters is on, with chapters "North" and "South", and "Nia Hall" the Chapter Coordinator of North
            // And "Ana Ruiz" of North and "Ben Cole" of South are on "Mentor Screening", made by a coordinator
            // When the sharing job has run and "Nia Hall" opens the Screening Board
            // Then she sees Ana and can decide her steps
            // And she does not see Ben
        }
    );

    test.fixme(
        'A reference answered on the public form is shared with staff @card:CHP-010',
        { tag: '@api' },
        async () => {
            // Tags: @card:CHP-010 @api @op:Chapters.queueSharing @guest @system
            // Given a coordinator asked "Pat Lee" for a reference for "Ana Ruiz"
            // When Pat answers on the public reference form, saved as the site guest
            // Then the Reference is queued for sharing, or shared by the nightly run when the guest cannot queue it
            // And a second coordinator can read Pat's answers
        }
    );

    test.fixme(
        'Save 200 Screening Progress records and they are shared in one queued job @card:CHP-010',
        { tag: '@api' },
        async () => {
            // Tags: @card:CHP-010 @api @op:Chapters.queueSharing @bulk
            // Given a coordinator and 200 volunteers
            // When the coordinator puts all 200 on "Mentor Screening" in one call
            // Then one PW_ChapterSharingQueue job is queued for them
            // And when it runs, every record has a PW_All_Staff share
        }
    );
});
