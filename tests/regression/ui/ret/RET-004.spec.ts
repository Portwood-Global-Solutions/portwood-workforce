// Regression script for RET-004 (UI, through the screens): Keep private notes and tags.
// Skeleton written by tools/generators/regression from the @card:RET-004 scenarios in
// score/acceptance/ret.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('RET-004 Keep private notes and tags', () => {
    test.fixme('A coordinator adds a note only staff can see @card:RET-004', { tag: '@ui' }, async () => {
        // Tags: @card:RET-004 @api @ui @op:Retention.addStaffNote @op:Retention.listStaffNotes
        // Given a coordinator has the Contact record page open for "Ana Ruiz"
        //   """
        //   {{org}}/lightning/o/Contact/list, then Ana Ruiz; the page holds the pwStaffNotes component
        //   """
        // When the coordinator types "Prefers mornings." in Staff notes and clicks Add
        // Then the Staff notes card shows "Prefers mornings." at the top, with the coordinator's name and today's date
        // And Ana has a Staff Note with that text
    });

    test.fixme('A coordinator tags a person Spanish speaker @card:RET-004', { tag: '@ui' }, async () => {
        // Tags: @card:RET-004 @api @ui @op:Retention.tagRecords @op:Retention.listTags
        // Given a coordinator has the Contact record page open for "Ana Ruiz"
        // And a tag "Spanish Speaker" used on 2 other volunteers
        // When the coordinator clicks Add tag, picks "Spanish Speaker", and saves
        // Then the card shows the tag "Spanish Speaker" on Ana
        // And Ana has a Tag Link to "Spanish Speaker"
        // And listTags shows "Spanish Speaker" with uses 3
    });

    test.fixme('Notes never show in the portal @card:RET-004', { tag: '@ui' }, async () => {
        // Tags: @card:RET-004 @api @ui @guest @security
        // Given a volunteer "Ana Ruiz" with the Staff Note "Prefers mornings."
        // And Ana is signed in to the portal
        // When Ana opens every page of the portal, My Dashboard and Profile among them
        // Then the text "Prefers mornings." appears on no portal page and in no portal answer
        // And the Portwood Volunteer (Portal) and Portwood Guest permission sets give no access to Staff Note
        //   """
        //   PW_Volunteer_Portal and PW_Guest have no object or field permission on PW_Staff_Note__c
        //   """
    });

    test.fixme('A tag that is too long says what to fix @card:RET-004', { tag: '@ui' }, async () => {
        // Tags: @card:RET-004 @api @ui @op:Retention.tagRecords @negative
        // Given a coordinator has the Contact record page open for "Ana Ruiz"
        // When the coordinator clicks Add tag, types a 41-letter tag name, and saves
        // Then the card shows the message for "PW_Error_Ret_Tag_Too_Long"
        // And Ana has no Tag Link
    });

    test.fixme('A blank note says what to fix @card:RET-004', { tag: '@ui' }, async () => {
        // Tags: @card:RET-004 @api @ui @op:Retention.addStaffNote @negative
        // Given a coordinator has the Contact record page open for "Ana Ruiz"
        // When the coordinator clicks Add with an empty note
        // Then the card shows the message for "PW_Error_Validation"
        // And Ana has no Staff Note
    });

    test.fixme('A person with 200 notes still shows the notes card @card:RET-004', { tag: '@ui' }, async () => {
        // Tags: @card:RET-004 @ui @op:Retention.listStaffNotes @bulk
        // Given a coordinator has the Contact record page open for "Ana Ruiz"
        // And Ana has 200 Staff Notes
        // When the coordinator scrolls the Staff notes card
        // Then the card shows the newest notes first, a page at a time
        // And the coordinator can reach every page with the keyboard alone
    });

    test.fixme('The Staff notes card works with the keyboard alone @card:RET-004', { tag: '@ui' }, async () => {
        // Tags: @card:RET-004 @ui @a11y
        // Given a coordinator has the Contact record page open for "Ana Ruiz"
        // When the coordinator adds a note and a tag using only the keyboard
        // Then every control is reachable with Tab and shows a visible focus ring
        // And the Jest accessibility check (sa11y) on pwStaffNotes finds no violations
    });
});
