// Regression script for CHP-005 (API, through the Apex REST resources): Chapters service: sharing.
// Skeleton written by tools/generators/regression from the @card:CHP-005 scenarios in
// score/acceptance/chp.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('CHP-005 Chapters service: sharing', () => {
    test.fixme(
        "Keep each chapter's public group membership in step with its Chapter Coordinator @card:CHP-005",
        { tag: '@api' },
        async () => {
            // Tags: @card:CHP-005 @api @op:Chapters.recalculateSharing @system
            // Given a Chapter "River City Chapter" whose public group has member "Casey Nguyen"
            // And the chapter's Chapter Coordinator was changed straight on the record to "Dana Brooks"
            // When the sharing for "River City Chapter" is recalculated
            // Then the chapter's public group has Dana as its only member
            // And Casey is no longer in the group
            // And the answer is 1, the number of chapters brought in step
            // And the call stays within 5 SOQL queries and 3 DML statements
        }
    );

    test.fixme('Recalculate sharing for 200 chapters in one call @card:CHP-005', { tag: '@api' }, async () => {
        // Tags: @card:CHP-005 @api @op:Chapters.recalculateSharing @system @bulk
        // Given 200 Chapters made by the factory, each with a different active coordinator, and public groups that are out of step
        // When the sharing for all 200 chapters is recalculated in one call
        // Then each chapter's public group has exactly its coordinator as member
        // And the answer is 200
        // And the call stays within 5 SOQL queries, 3 DML statements, and 3000 ms of CPU
    });

    test.fixme(
        'Recalculating sharing for more than 200 chapters at once is refused @card:CHP-005',
        { tag: '@api' },
        async () => {
            // Tags: @card:CHP-005 @api @op:Chapters.recalculateSharing @system @negative
            // Given 201 Chapters made by the factory
            // When the sharing for all 201 chapters is recalculated in one call
            // Then the call is refused with "PW_Error_Too_Many"
        }
    );

    test.fixme(
        "Share records in a chapter with the chapter's group, and take back old shares @card:CHP-005",
        { tag: '@api' },
        async () => {
            // Tags: @card:CHP-005 @api @op:Chapters.shareChapterRecords @system
            // Given Chapters "River City Chapter" coordinated by "Casey Nguyen" and "North Chapter" coordinated by "Dana Brooks", each with its public group
            // And a Program "Youth Tutoring", a volunteer "Ana Ruiz", and a Time Entry for Ana, all with Chapter "River City Chapter"
            // And a PW_Chapter_Member__c share of "Youth Tutoring" with North Chapter's group, left from before
            // When the chapter records are shared for those three records
            //   """
            //   Program share = PW_Program__Share (ParentId, UserOrGroupId, AccessLevel Edit, RowCause PW_Chapter_Member__c)
            //   Contact share = ContactShare (ContactId, UserOrGroupId, ContactAccessLevel Edit, RowCause Manual)
            //   """
            // Then River City Chapter's group has an Edit share of the Program, Ana's Contact, and the Time Entry
            // And the old share of "Youth Tutoring" with North Chapter's group is gone
            // And the answer counts the shares written and removed
            // And the call stays within 8 SOQL queries and 2 DML statements
        }
    );

    test.fixme('Share 200 records in one call @card:CHP-005', { tag: '@api' }, async () => {
        // Tags: @card:CHP-005 @api @op:Chapters.shareChapterRecords @system @bulk
        // Given a Chapter "River City Chapter" with its public group
        // And 200 volunteers made by the factory with Chapter "River City Chapter"
        // When the chapter records are shared for all 200 in one call
        // Then each volunteer's Contact has one Manual share with the chapter's group
        // And the call stays within 8 SOQL queries, 2 DML statements, and 3000 ms of CPU
    });

    test.fixme(
        'Sharing a record that cannot belong to a chapter is refused @card:CHP-005',
        { tag: '@api' },
        async () => {
            // Tags: @card:CHP-005 @api @op:Chapters.shareChapterRecords @system @negative
            // Given an Account "Acme Logistics"
            // When the chapter records are shared for the Account
            // Then the call is refused with "PW_Error_Chp_Wrong_Object"
            // And no share is written
        }
    );
});
