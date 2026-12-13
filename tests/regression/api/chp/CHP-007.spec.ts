// Regression script for CHP-007 (API, through the Apex REST resources): Chapters service: chapter staff and the all-staff group.
// Skeleton written by tools/generators/regression from the @card:CHP-007 scenarios in
// score/acceptance/chp.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('CHP-007 Chapters service: chapter staff and the all-staff group', () => {
    test.fixme("A chapter's staff join the chapter's group @card:CHP-007", { tag: '@api' }, async () => {
        // Tags: @card:CHP-007 @api @op:Chapters.recalculateSharing @system @security
        // Given a Chapter "North Chapter" coordinated by "Nia Park", with its public group
        // And coordinators "Kim Diaz" and "Lee Moss" and a shift lead "Sam Ortiz" on North Chapter's Chapter Staff list
        //   """
        //   PW_Chapter_Staff__c (PW_Chapter__c, PW_User__c)
        //   """
        // When the sharing for "North Chapter" is recalculated
        // Then North Chapter's group has exactly Nia, Kim, Lee, and Sam as members
        // And when Lee's Chapter Staff record is deleted, Lee leaves the group in the job that change queues
    });

    test.fixme(
        'The all-staff group follows the staff permission set groups @card:CHP-007',
        { tag: '@api' },
        async () => {
            // Tags: @card:CHP-007 @api @op:Chapters.recalculateSharing @system @security
            // Given users "Kim Diaz" with PW_Coordinator, "Sam Ortiz" with PW_Shift_Lead, "Eve Long" with PW_Event_Staff, and "Nia Park" with only PW_Chapter_Coordinator
            // When the sharing is recalculated
            // Then the group PW_All_Staff has Kim, Sam, and Eve as members, and not Nia
            // And when Sam's PW_Shift_Lead group is removed, Sam leaves PW_All_Staff at the next run
        }
    );

    test.fixme(
        'A record with no chapter is shared with all staff until it has one @card:CHP-007',
        { tag: '@api' },
        async () => {
            // Tags: @card:CHP-007 @api @op:Chapters.shareChapterRecords @system @security
            // Given Chapters is on, and a Program "Food Rescue" with no Chapter
            // When the chapter records are shared for "Food Rescue"
            //   """
            //   Program share = PW_Program__Share (ParentId, UserOrGroupId PW_All_Staff, AccessLevel Edit, RowCause PW_All_Staff__c)
            //   """
            // Then "Food Rescue" has an Edit share with PW_All_Staff
            // And when "Food Rescue" moves to "North Chapter" and is shared again, the PW_All_Staff share is gone and North Chapter's group has an Edit share
        }
    );

    test.fixme('With Chapters off, every record is shared with all staff @card:CHP-007', { tag: '@api' }, async () => {
        // Tags: @card:CHP-007 @api @op:Chapters.shareChapterRecords @system
        // Given Chapters is off, and a Program "Food Rescue" and a Time Entry with Chapter "North Chapter" from before
        // When the chapter records are shared for both
        // Then each has an Edit share with PW_All_Staff, reason PW_All_Staff__c
        // And the call is not refused with "PW_Error_Feature_Off"
        // And no Contact gets a PW_All_Staff share
    });

    test.fixme("Keep 200 chapters' staff in step in one call @card:CHP-007", { tag: '@api' }, async () => {
        // Tags: @card:CHP-007 @api @op:Chapters.recalculateSharing @system @bulk
        // Given 200 Chapters made by the factory, each with a coordinator and 5 Chapter Staff users, and groups that are out of step
        // When the sharing for all 200 chapters is recalculated in one call
        // Then each chapter's group has exactly its coordinator and its 5 staff
        // And the call stays within 5 SOQL queries, 3 DML statements, and 3000 ms of CPU
    });
});
