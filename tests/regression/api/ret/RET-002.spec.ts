// Regression script for RET-002 (API, through the Apex REST resources): Retention service: notes.
// Skeleton written by tools/generators/regression from the @card:RET-002 scenarios in
// score/acceptance/ret.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('RET-002 Retention service: notes', () => {
    test.fixme('Add a private staff note to a volunteer @card:RET-002', { tag: '@api' }, async () => {
        // Tags: @card:RET-002 @api @op:Retention.addStaffNote
        // Given a coordinator
        // And a volunteer "Ana Ruiz"
        // When the coordinator adds the note "Prefers mornings. Ask her about leading the Saturday sort." to Ana
        //   """
        //   { "input": { "contactId": "{Ana Ruiz}", "body": "Prefers mornings. Ask her about leading the Saturday sort." } }
        //   """
        // Then Ana has a Staff Note with that text
        //   """
        //   Staff Note = PW_Staff_Note__c (PW_Contact__c = Ana, PW_Body__c)
        //   """
        // And the answer is a StaffNoteView with the note's Id, its text, the coordinator's name as authorName, and createdAt now
    });

    test.fixme('Add staff note is refused when the note is blank @card:RET-002', { tag: '@api' }, async () => {
        // Tags: @card:RET-002 @api @op:Retention.addStaffNote @negative
        // Given a coordinator
        // And a volunteer "Ana Ruiz"
        // When the coordinator adds a blank note to Ana
        //   """
        //   { "input": { "contactId": "{Ana Ruiz}", "body": "" } }
        //   """
        // Then the call is refused with "PW_Error_Validation"
        // And Ana has no Staff Note
    });

    test.fixme(
        'Add staff note changes nothing for a user without a Portwood permission set @card:RET-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:RET-002 @api @op:Retention.addStaffNote @negative @security
            // Given a user with no Portwood permission set
            // And a volunteer "Ana Ruiz"
            // When that user adds the note "Test" to Ana
            // Then the call is refused
            // And Ana has no Staff Note
        }
    );

    test.fixme('Add a staff note to a volunteer who already has 200 notes @card:RET-002', { tag: '@api' }, async () => {
        // Tags: @card:RET-002 @api @op:Retention.addStaffNote @bulk
        // Given a coordinator
        // And a volunteer "Ana Ruiz" with 200 Staff Notes
        // When the coordinator adds the note "Note 201" to Ana
        // Then Ana has 201 Staff Notes
        // And the call stays within 1 SOQL query, 1 DML statement, and 300 ms of CPU
    });

    test.fixme("A volunteer's private staff notes, newest first @card:RET-002", { tag: '@api' }, async () => {
        // Tags: @card:RET-002 @api @op:Retention.listStaffNotes
        // Given a coordinator
        // And a volunteer "Ana Ruiz" with these Staff Notes:
        //   | Note                         | Created     |
        //   | Asked about Spanish shifts.  | 10 days ago |
        //   | Great with new volunteers.   | 3 days ago  |
        //   | Called about her new hours.  | today       |
        // And a volunteer "Ben Cole" with the Staff Note "Ben's note"
        // When the coordinator lists Ana's staff notes
        // Then the answer has 3 StaffNoteViews in this order: "Called about her new hours.", "Great with new volunteers.", "Asked about Spanish shifts."
        // And each has an authorName and createdAt
        // And "Ben's note" is not in the answer
    });

    test.fixme('Staff notes for a person who was deleted are refused @card:RET-002', { tag: '@api' }, async () => {
        // Tags: @card:RET-002 @api @op:Retention.listStaffNotes @negative
        // Given a coordinator
        // And a person "Gone Person" who was deleted
        // When the coordinator lists Gone Person's staff notes
        // Then the call is refused with "PW_Error_Not_Found"
    });

    test.fixme(
        'Put tags on volunteers, programs, roles, or shifts; new tags are made as needed @card:RET-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:RET-002 @api @op:Retention.tagRecords
            // Given a coordinator
            // And a tag "Board Member" exists
            // And a volunteer "Ana Ruiz", a program "Food Rescue", a role "Driver" in "Food Rescue", and a shift "Saturday Sort"
            // And no tag "Spanish Speaker" exists yet
            // When the coordinator tags Ana, "Food Rescue", "Driver", and "Saturday Sort" with "Spanish Speaker" and "Board Member"
            //   """
            //   { "request": { "recordIds": ["{Ana Ruiz}", "{Food Rescue}", "{Driver}", "{Saturday Sort}"], "tagNames": ["Spanish Speaker", "Board Member"] } }
            //   """
            // Then a Tag "Spanish Speaker" exists, Active
            // And there is still exactly one Tag "Board Member"
            // And each of the four records has a Tag Link to "Spanish Speaker" and one to "Board Member"
            //   """
            //   Tag = PW_Tag__c (Name, PW_Active__c)
            //   Tag Link = PW_Tag_Link__c (PW_Tag__c, and one of PW_Contact__c, PW_Program__c, PW_Role__c, PW_Shift__c)
            //   """
            // And the answer has 4 RecordResults with success true
        }
    );

    test.fixme('Tagging a record again does not make a second link @card:RET-002', { tag: '@api' }, async () => {
        // Tags: @card:RET-002 @api @op:Retention.tagRecords
        // Given a coordinator
        // And a volunteer "Ana Ruiz" tagged "Spanish Speaker"
        // When the coordinator tags Ana with "Spanish Speaker" again
        // Then Ana has exactly one Tag Link to "Spanish Speaker"
        // And the answer has 1 RecordResult with success true
    });

    test.fixme('Tag records is refused: Keep tags under 40 letters @card:RET-002', { tag: '@api' }, async () => {
        // Tags: @card:RET-002 @api @op:Retention.tagRecords @negative
        // Given a coordinator
        // And a volunteer "Ana Ruiz"
        // When the coordinator tags Ana with a 41-letter tag name "Speaks Spanish and Portuguese and Italian"
        // Then the call is refused with "PW_Error_Ret_Tag_Too_Long"
        // And no Tag and no Tag Link is created
    });

    test.fixme(
        'Tag records is refused: Only volunteers, programs, roles, and shifts can carry tags @card:RET-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:RET-002 @api @op:Retention.tagRecords @negative
            // Given a coordinator
            // And an Account "Acme Corp"
            // When the coordinator tags "Acme Corp" with "Spanish Speaker"
            //   """
            //   recordIds holds an Account Id, which is not a Contact, PW_Program__c, PW_Role__c, or PW_Shift__c
            //   """
            // Then the call is refused with "PW_Error_Ret_Untaggable_Record"
            // And no Tag and no Tag Link is created
        }
    );

    test.fixme('Tag records is refused for more than 200 records @card:RET-002', { tag: '@api' }, async () => {
        // Tags: @card:RET-002 @api @op:Retention.tagRecords @negative
        // Given a coordinator
        // And 201 volunteers
        // When the coordinator tags all 201 volunteers with "Spanish Speaker" in one call
        // Then the call is refused with "PW_Error_Too_Many"
        // And no Tag Link is created
    });

    test.fixme('Tag 200 volunteers in one call @card:RET-002', { tag: '@api' }, async () => {
        // Tags: @card:RET-002 @api @op:Retention.tagRecords @bulk
        // Given a coordinator
        // And 200 volunteers
        // When the coordinator tags all 200 volunteers with "Spring Drive" and "Driver"
        // Then each of the 200 volunteers has a Tag Link to "Spring Drive" and one to "Driver"
        // And the answer has 200 RecordResults with success true
        // And the call stays within 2 SOQL queries, 2 DML statements, and 1000 ms of CPU
    });

    test.fixme('Tags with how often each is used @card:RET-002', { tag: '@api' }, async () => {
        // Tags: @card:RET-002 @api @op:Retention.listTags
        // Given a coordinator
        // And a tag "Spanish Speaker" on 3 volunteers and 1 shift
        // And a tag "Board Member" on 2 volunteers
        // And a tag "Unused" on nothing
        // When the coordinator lists the tags
        // Then the answer has TagViews "Spanish Speaker" with uses 4, "Board Member" with uses 2, and "Unused" with uses 0
    });
});
