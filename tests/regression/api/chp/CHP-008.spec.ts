// Regression script for CHP-008 (API, through the Apex REST resources): Chapters sharing: share volunteers through their Account.
// Skeleton written by tools/generators/regression from the @card:CHP-008 scenarios in
// score/acceptance/chp.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('CHP-008 Chapters sharing: share volunteers through their Account', () => {
    test.fixme(
        'Volunteers are shared with all staff and their chapter through a Contact share @card:CHP-008',
        { tag: '@api' },
        async () => {
            // Tags: @card:CHP-008 @api @op:Chapters.shareChapterRecords @system @security
            // Given the org's Account and Contact sharing are Private
            // And Chapters is on, and volunteers "Ana Ruiz" with Chapter "River City Chapter" and "Ben Ortiz" with no Chapter, each with a household Account
            // When the chapter records are shared for Ana and Ben
            //   """
            //   Contact share = ContactShare (ContactId, UserOrGroupId, ContactAccessLevel Edit, RowCause Manual)
            //   """
            // Then Ana's Contact has an Edit share with PW_All_Staff and one with River City Chapter's group
            // And Ben's Contact has an Edit share with PW_All_Staff only
            // And a user with only PW_Coordinator can read and edit both, and a user with only PW_Chapter_Coordinator for River City Chapter can read Ana and not Ben
        }
    );

    test.fixme(
        'When Contact sharing follows the Account, volunteers are shared through their household Account @card:CHP-008',
        { tag: '@api' },
        async () => {
            // Tags: @card:CHP-008 @api @op:Chapters.shareChapterRecords @system @security
            // Given the org's Account sharing is Private and its Contact sharing is Controlled by Parent
            // And a volunteer "Ana Ruiz" with Chapter "River City Chapter" in Account "Ruiz Household" (Household checked)
            // And a volunteer "Cy Lane" in company Account "Acme Logistics" with another Contact "Dee Moss" who is not a volunteer
            // When the chapter records are shared for Ana and Cy
            //   """
            //   Account share = AccountShare (AccountId, UserOrGroupId, AccountAccessLevel, OpportunityAccessLevel None, CaseAccessLevel None, RowCause Manual)
            //   """
            // Then "Ruiz Household" has an Edit share with PW_All_Staff and one with River City Chapter's group, and no ContactShare is written
            // And "Acme Logistics" has a Read share with PW_All_Staff, so staff can read Cy and Dee but edit neither
            // And a user with only PW_Shift_Lead can edit Ana but not "Ruiz Household"
        }
    );

    test.fixme(
        'A volunteer with no Account gets no share until they have one @card:CHP-008',
        { tag: '@api' },
        async () => {
            // Tags: @card:CHP-008 @api @op:Chapters.shareChapterRecords @system @negative
            // Given the org's Contact sharing is Private, and Make Households is off
            // And a volunteer "Eli Park" with no Account
            // When the chapter records are shared for Eli
            // Then no share is written for Eli and the call does not fail
            // And when Eli gets a household Account and PW_ChapterSharingJob runs, Eli's Contact has an Edit share with PW_All_Staff
        }
    );

    test.fixme(
        'A new program is shared with staff in seconds, not at night @card:CHP-008',
        { tag: '@api' },
        async () => {
            // Tags: @card:CHP-008 @api @op:Chapters.queueSharing @system
            // Given Chapters is off, and a coordinator "Kim Diaz" and a coordinator "Lee Park", both in PW_All_Staff
            // When "Kim Diaz" saves a new Program "Book Drive" and the service calls Chapters.queueSharing for it
            // Then one PW_ChapterSharingQueue job is queued
            // And when the job runs, "Book Drive" has an Edit share with PW_All_Staff and "Lee Park" can edit it
        }
    );
});
