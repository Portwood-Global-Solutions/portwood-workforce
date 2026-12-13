// Regression script for PPL-001 (API, through the Apex REST resources): People service: find people.
// Skeleton written by tools/generators/regression from the @card:PPL-001 scenarios in
// score/acceptance/ppl.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PPL-001 People service: find people', () => {
    test.fixme('Find people by part of a name or an email @card:PPL-001', { tag: '@api' }, async () => {
        // Tags: @card:PPL-001 @api @op:People.listPeople
        // Given a coordinator
        // And volunteers "Ana Ruiz" (ana@example.org), "Ben Ruiz" (ben@example.org), and "Cara Lee" (cara.ruiz@example.org)
        //   """
        //   Contact (FirstName, LastName, Email, PW_Volunteer_Status__c)
        //   """
        // When the coordinator searches people for "ruiz"
        // Then the answer has 3 PersonSummaries in this order: "Cara Lee", "Ana Ruiz", "Ben Ruiz"
        // And each has only contactId, name, email, volunteerStatus, and chapterName
        // And hasMore is false
    });

    test.fixme('People come a page at a time @card:PPL-001', { tag: '@api' }, async () => {
        // Tags: @card:PPL-001 @api @op:People.listPeople
        // Given a coordinator
        // And 30 volunteers whose last name is "Smith"
        // When the coordinator searches people for "smith" with pageSize 25
        // Then the answer has 25 PersonSummaries, pageNumber 1, and hasMore true
        // And asking for pageNumber 2 answers the other 5, with hasMore false
    });

    test.fixme('A search shorter than two letters is refused @card:PPL-001', { tag: '@api' }, async () => {
        // Tags: @card:PPL-001 @api @op:People.listPeople @negative
        // Given a coordinator
        // When the coordinator searches people for "a"
        // Then the call is refused with "PW_Error_Validation"
    });

    test.fixme(
        "A Chapter Coordinator finds only their own chapter's people @card:PPL-001",
        { tag: '@api' },
        async () => {
            // Tags: @card:PPL-001 @api @op:People.listPeople @security
            // Given a Chapter Coordinator for chapter "North"
            // And a volunteer "Ana Ruiz" in chapter "North" and a volunteer "Ben Ruiz" in chapter "South"
            //   """
            //   Contact.PW_Chapter__c -> PW_Chapter__c by Name
            //   """
            // When the Chapter Coordinator searches people for "ruiz"
            // Then the answer has 1 PersonSummary, "Ana Ruiz", with chapterName "North"
        }
    );

    test.fixme('Searching 200 people stays within budget @card:PPL-001', { tag: '@api' }, async () => {
        // Tags: @card:PPL-001 @api @op:People.listPeople @bulk
        // Given a coordinator
        // And 200 volunteers whose email ends in "@example.org"
        // When the coordinator searches people for "example.org"
        // Then the answer has 25 PersonSummaries and hasMore true
        // And the call stays within 1 SOQL query, 0 DML statements, 1000 ms of CPU, and 51 rows
    });
});
