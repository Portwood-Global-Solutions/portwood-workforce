// Regression script for CHP-001 (API, through the Apex REST resources): Chapters service.
// Skeleton written by tools/generators/regression from the @card:CHP-001 scenarios in
// score/acceptance/chp.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('CHP-001 Chapters service', () => {
    test.fixme(
        'Save a chapter and its coordinators, and keep its sharing group in step @card:CHP-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:CHP-001 @api @op:Chapters.saveChapter
            // Given an admin
            // And Portwood Settings has Chapters On checked
            // And an active Salesforce user "Casey Nguyen" with the ChapterCoordinator permission set
            // When the admin saves a chapter "River City Chapter" in region "East" with Casey as coordinator
            //   """
            //   draft = { name: "River City Chapter", region: "East", coordinatorUserIds: [<Casey>] }
            //   Chapter = PW_Chapter__c (Name, PW_Region__c, PW_Coordinator__c, PW_Active__c)
            //   Sharing group = Group (Type Regular) with GroupMember rows
            //   """
            // Then a Chapter "River City Chapter" exists with Region "East" and Chapter Coordinator Casey
            // And a public group for the chapter exists whose only member is Casey
            // And the answer has name "River City Chapter", region "East", and coordinatorNames ["Casey Nguyen"]
            // And the call stays within 4 SOQL queries and 3 DML statements
        }
    );

    test.fixme(
        'Save chapter is refused: Chapter coordinators must be active Salesforce users @card:CHP-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:CHP-001 @api @op:Chapters.saveChapter @negative
            // Given an admin
            // And a Salesforce user "Dana Brooks" who is inactive
            // When the admin saves a chapter "Lakeside Chapter" with Dana as coordinator
            // Then the call is refused with "PW_Error_Chp_Not_Coordinator_User"
            // And no Chapter "Lakeside Chapter" is created
            // And no public group is created for it
        }
    );

    test.fixme('Save chapter is refused when the chapter has no name @card:CHP-001', { tag: '@api' }, async () => {
        // Tags: @card:CHP-001 @api @op:Chapters.saveChapter @negative
        // Given an admin
        // And an active user "Casey Nguyen" with the ChapterCoordinator permission set
        // When the admin saves a chapter with a blank name and Casey as coordinator
        // Then the call is refused with "PW_Error_Validation"
        // And no Chapter is created
    });

    test.fixme(
        'A user with no Portwood permission set cannot save a chapter @card:CHP-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:CHP-001 @api @op:Chapters.saveChapter @negative @security
            // Given a user with none of the Admin, Coordinator, or ChapterCoordinator permission sets
            // And an active user "Casey Nguyen"
            // When that user saves a chapter "Valley Chapter" with Casey as coordinator
            // Then the call is refused, because the user may not create Chapters
            // And no Chapter "Valley Chapter" is created
            // And no public group is created or changed
        }
    );

    test.fixme('Chapters with their scorecards @card:CHP-001', { tag: '@api' }, async () => {
        // Tags: @card:CHP-001 @api @op:Chapters.listChapters
        // Given a coordinator
        // And a Chapter "North Chapter" coordinated by "Casey Nguyen"
        // And 3 volunteers whose Chapter is "North Chapter"
        // And 2 Programs whose Chapter is "North Chapter"
        // And this year those volunteers have Assignments with Hours Status "Approved" totaling 25 hours
        // And one Shift this year in a North Chapter program with People Needed 10 and 8 people Confirmed or Completed
        // And a Chapter "Lakeside Chapter" with no volunteers or programs
        // When the coordinator lists chapters for this year
        // Then the "North Chapter" row has coordinatorNames ["Casey Nguyen"], volunteers 3, programs 2, hoursThisYear 25, and fillRate 0.80
        // And the "Lakeside Chapter" row has volunteers 0, programs 0, and hoursThisYear 0
        // And the call stays within 5 SOQL queries and 0 DML statements
    });

    test.fixme(
        'Listing chapters is refused when the range ends before it starts @card:CHP-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:CHP-001 @api @op:Chapters.listChapters @negative
            // Given a coordinator
            // When the coordinator lists chapters from 10 days from today to today
            // Then the call is refused with "PW_Error_Validation"
        }
    );

    test.fixme('Put programs, events, or volunteers into a chapter @card:CHP-001', { tag: '@api' }, async () => {
        // Tags: @card:CHP-001 @api @op:Chapters.assignToChapter
        // Given a coordinator
        // And a Chapter "River City Chapter"
        // And a Program "Youth Tutoring", an Event "Spring 5K", and a volunteer "Ana Ruiz", none in a chapter
        // When the coordinator puts all three into "River City Chapter"
        //   """
        //   request = { chapterId: <River City>, recordIds: [<Youth Tutoring>, <Spring 5K>, <Ana>] }
        //   Program.PW_Chapter__c, Event.PW_Chapter__c, Contact.PW_Chapter__c
        //   """
        // Then the Program, the Event, and Ana's Contact each have Chapter "River City Chapter"
        // And the answer has 3 results, each with success true and the record's Id
        // And the call stays within 1 SOQL query and 3 DML statements
    });

    test.fixme(
        'Assign to chapter is refused: Only programs, events, and volunteers can belong to a chapter @card:CHP-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:CHP-001 @api @op:Chapters.assignToChapter @negative
            // Given a coordinator
            // And a Chapter "River City Chapter"
            // And an Account "Acme Logistics" and a Shift "Saturday Food Sort"
            // When the coordinator puts the Account and the Shift into "River City Chapter"
            // Then the call is refused with "PW_Error_Chp_Wrong_Object"
            // And the Account and the Shift are unchanged
        }
    );

    test.fixme(
        'Putting more than 200 records into a chapter at once is refused @card:CHP-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:CHP-001 @api @op:Chapters.assignToChapter @negative
            // Given a coordinator
            // And a Chapter "River City Chapter"
            // And 201 volunteers made by the factory
            // When the coordinator puts all 201 into "River City Chapter"
            // Then the call is refused with "PW_Error_Too_Many"
            // And no volunteer's Chapter changes
        }
    );

    test.fixme(
        "Keep each chapter's public group membership in step with its coordinators @card:CHP-001",
        { tag: '@api' },
        async () => {
            // Tags: @card:CHP-001 @api @op:Chapters.recalculateSharing @system
            // Given a Chapter "River City Chapter" whose public group has member "Casey Nguyen"
            // And the chapter's Chapter Coordinator was changed straight on the record to "Dana Brooks"
            // When the sharing for "River City Chapter" is recalculated
            // Then the chapter's public group has Dana as its only member
            // And Casey is no longer in the group
            // And the answer is 1, the number of chapters brought in step
            // And the call stays within 3 SOQL queries and 3 DML statements
        }
    );

    test.fixme('Recalculate sharing for 200 chapters in one call @card:CHP-001', { tag: '@api' }, async () => {
        // Tags: @card:CHP-001 @api @op:Chapters.recalculateSharing @system @bulk
        // Given 200 Chapters made by the factory, each with a different active coordinator, and public groups that are out of step
        // When the sharing for all 200 chapters is recalculated in one call
        // Then each chapter's public group has exactly its coordinator as member
        // And the answer is 200
        // And the call stays within 3 SOQL queries, 3 DML statements, and 2000 ms of CPU
    });

    test.fixme(
        'Recalculating sharing for more than 200 chapters at once is refused @card:CHP-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:CHP-001 @api @op:Chapters.recalculateSharing @system @negative
            // Given 201 Chapters made by the factory
            // When the sharing for all 201 chapters is recalculated in one call
            // Then the call is refused with "PW_Error_Too_Many"
        }
    );

    test.fixme('Chapters anyone can see and follow @card:CHP-001', { tag: '@api' }, async () => {
        // Tags: @card:CHP-001 @api @op:Chapters.listPublicChapters @public
        // Given no session
        // And active Chapters "North Chapter" (region "West") and "River City Chapter" (region "East"), each with a Chapter Email and Chapter Phone
        // And a Chapter "Old Town Chapter" that is not Active
        // When someone lists the public chapters
        // Then the answer lists "North Chapter" and "River City Chapter" with their chapterId, name, and region
        // And "Old Town Chapter" is not in the answer
        // And no answer row holds an email, a phone, or a coordinator
        // And the call stays within 1 SOQL query and 0 DML statements
    });

    test.fixme('The chapters the signed-in volunteer follows @card:CHP-001', { tag: '@api' }, async () => {
        // Tags: @card:CHP-001 @api @op:Chapters.listMyChapters @guest
        // Given a volunteer "Ana Ruiz" with Chapter Follow records for "North Chapter" and "River City Chapter"
        // And a volunteer "Ben Cole" with a Chapter Follow for "Lakeside Chapter"
        // And Ana is signed in to the portal
        // When Ana lists the chapters she follows
        // Then the answer lists "North Chapter" and "River City Chapter"
        // And "Lakeside Chapter" is not in the answer
    });

    test.fixme(
        'Replace the set of chapters the signed-in volunteer follows @card:CHP-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:CHP-001 @api @op:Chapters.followChapters @guest
            // Given active Chapters "North Chapter", "River City Chapter", and "Lakeside Chapter"
            // And a volunteer "Ana Ruiz" with a Chapter Follow for "North Chapter"
            // And Ana is signed in to the portal
            // When Ana sets the chapters she follows to "River City Chapter" and "Lakeside Chapter"
            //   """
            //   chapterIds = [<River City>, <Lakeside>]
            //   Chapter Follow = PW_Chapter_Follow__c (PW_Chapter__c, PW_Contact__c)
            //   """
            // Then Ana has Chapter Follow records for "River City Chapter" and "Lakeside Chapter" only
            // And her Chapter Follow for "North Chapter" is gone
            // And the answer lists "River City Chapter" and "Lakeside Chapter"
            // And the call stays within 2 SOQL queries and 2 DML statements
        }
    );

    test.fixme('Following is refused for an Id that is not a chapter @card:CHP-001', { tag: '@api' }, async () => {
        // Tags: @card:CHP-001 @api @op:Chapters.followChapters @guest @negative @security
        // Given a volunteer "Ana Ruiz" with a Chapter Follow for "North Chapter"
        // And another volunteer "Ben Cole"
        // And Ana is signed in to the portal
        // When Ana sets the chapters she follows to Ben's Contact Id
        // Then the call is refused with "PW_Error_Not_Authorized" and status 400
        // And Ana still follows "North Chapter" only
    });

    test.fixme('Following more than 20 chapters at once is refused @card:CHP-001', { tag: '@api' }, async () => {
        // Tags: @card:CHP-001 @api @op:Chapters.followChapters @guest @negative
        // Given 21 active Chapters made by the factory
        // And a volunteer "Ana Ruiz" is signed in to the portal
        // When Ana sets the chapters she follows to all 21
        // Then the call is refused with "PW_Error_Validation" and status 400
        // And Ana has no new Chapter Follow records
    });

    test.fixme('Follow 20 chapters in one call @card:CHP-001', { tag: '@api' }, async () => {
        // Tags: @card:CHP-001 @api @op:Chapters.followChapters @guest @bulk
        // Given 20 active Chapters made by the factory
        // And a volunteer "Ana Ruiz" with Chapter Follow records for 5 other chapters
        // And Ana is signed in to the portal
        // When Ana sets the chapters she follows to all 20
        // Then Ana has exactly 20 Chapter Follow records, one for each of those chapters
        // And the call stays within 2 SOQL queries, 2 DML statements, and 300 ms of CPU
    });

    test.fixme(
        'Chapters core refuses a missing, expired, or forged session @card:CHP-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:CHP-001 @api @op:Chapters.listMyChapters @op:Chapters.followChapters @guest @negative @security
            // Given a volunteer "Ana Ruiz" with a Chapter Follow for "North Chapter"
            // And Ana has a portal session that has expired, one that was revoked, and one with only the kiosk scope
            // When each of listMyChapters and followChapters is called with each of these sessions
            //   | session                          |
            //   | none                             |
            //   | blank                            |
            //   | Ana's expired session            |
            //   | Ana's revoked session            |
            //   | a forged session key             |
            //   | a session without the self scope |
            // Then every call is refused with "PW_Error_Not_Authorized" and status 401
            // And no query runs before the refusal
            // And Ana still follows "North Chapter" only
        }
    );
});
