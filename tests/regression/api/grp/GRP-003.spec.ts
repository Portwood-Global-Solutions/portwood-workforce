// Regression script for GRP-003 (API, through the Apex REST resources): Groups service: requirements.
// Skeleton written by tools/generators/regression from the @card:GRP-003 scenarios in
// score/acceptance/grp.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('GRP-003 Groups service: requirements', () => {
    test.fixme(
        'Track court, school, or scholarship hours against a target @card:GRP-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:GRP-003 @api @op:Groups.saveServiceRequirement
            // Given a coordinator
            // And a volunteer "Jordan Lee" with no Service Requirement
            // When the coordinator saves a "School" requirement for Jordan of 40 hours due 60 days from today, with supervisor "Ms. Grant" at "grant@school.example.org"
            //   """
            //   draft = { contactId: <Jordan>, kind: "School", targetHours: 40, dueDate: <today+60>,
            //             supervisorName: "Ms. Grant", supervisorEmail: "grant@school.example.org" }
            //   Service Requirement = PW_Service_Requirement__c (PW_Contact__c, PW_Requirement_Type__c, PW_Target_Hours__c,
            //                         PW_Due_Date__c, PW_Supervisor_Name__c, PW_Supervisor_Email__c, PW_Status__c)
            //   """
            // Then a Service Requirement exists for Jordan with Type "School", Target Hours 40, the Due Date 60 days from today, Supervisor Name "Ms. Grant", and Status "Active"
            // And the answer has contactName "Jordan Lee", kind "School", targetHours 40, hoursDone 0, status "Active", pace "On Track", letterReady false, and no letter
            // And the call stays within 3 SOQL queries and 1 DML statement
        }
    );

    test.fixme(
        'Save service requirement is refused with a target of zero hours @card:GRP-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:GRP-003 @api @op:Groups.saveServiceRequirement @negative
            // Given a coordinator
            // And a volunteer "Jordan Lee"
            // When the coordinator saves a "Court Ordered" requirement for Jordan of 0 hours due 30 days from today
            // Then the call is refused with "PW_Error_Validation"
            // And no Service Requirement is created
        }
    );

    test.fixme(
        'A user with no Portwood permission set cannot save a service requirement @card:GRP-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:GRP-003 @api @op:Groups.saveServiceRequirement @negative @security
            // Given a user with none of the Admin, Coordinator, or ChapterCoordinator permission set groups
            // And a volunteer "Jordan Lee"
            // When that user saves a "School" requirement for Jordan of 40 hours
            // Then the call is refused with "PW_Error_Not_Authorized" before the service runs
            // And no Service Requirement is created
        }
    );

    test.fixme('Service requirements for volunteers, with progress @card:GRP-003', { tag: '@api' }, async () => {
        // Tags: @card:GRP-003 @api @op:Groups.listServiceRequirements
        // Given a coordinator
        // And "Jordan Lee" has a "School" requirement of 40 hours with Approved Time Entries of 10 and 20 hours and a Pending Time Entry of 5 hours tied to it
        // And "Sam Patel" has a "Court Ordered" requirement of 20 hours with no hours yet
        // When the coordinator lists the service requirements of Jordan and Sam
        // Then Jordan's row has targetHours 40 and hoursDone 30
        // And Sam's row has targetHours 20 and hoursDone 0
        // And each row has contactName, kind, dueDate, status, and pace
    });

    test.fixme(
        "A requirement's pace says whether the hours keep up with the time used @card:GRP-003",
        { tag: '@api' },
        async () => {
            // Tags: @card:GRP-003 @api @op:Groups.listServiceRequirements
            // Given a coordinator
            // And "Jordan Lee" has a "School" requirement of 40 hours made 30 days ago and due 30 days from today, with 25 Approved hours
            // And "Sam Patel" has a "Court Ordered" requirement of 40 hours made 30 days ago and due 30 days from today, with 10 Approved hours
            // And "Ana Ruiz" has a "Scholarship" requirement of 20 hours with no due date and no hours
            // When the coordinator lists the service requirements of Jordan, Sam, and Ana
            // Then Jordan's pace is "On Track", because 25 is at least 40 times 30 / 60
            // And Sam's pace is "Behind"
            // And Ana's pace is "On Track", because there is no due date
        }
    );

    test.fixme(
        'Listing service requirements for more than 200 people is refused @card:GRP-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:GRP-003 @api @op:Groups.listServiceRequirements @negative
            // Given a coordinator
            // And 201 volunteers made by the factory
            // When the coordinator lists the service requirements of all 201
            // Then the call is refused with "PW_Error_Too_Many"
        }
    );

    test.fixme('List the service requirements of 200 people in one call @card:GRP-003', { tag: '@api' }, async () => {
        // Tags: @card:GRP-003 @api @op:Groups.listServiceRequirements @bulk
        // Given a coordinator
        // And 200 volunteers, each with a "School" requirement of 40 hours and two Approved Time Entries of 5 hours tied to it
        // When the coordinator lists the service requirements of all 200
        // Then the answer lists 200 rows, each with hoursDone 10
        // And the call stays within 3 SOQL queries, 0 DML statements, and 1000 ms of CPU
    });

    test.fixme(
        "The signed-in volunteer's service requirements and progress @card:GRP-003",
        { tag: '@api' },
        async () => {
            // Tags: @card:GRP-003 @api @op:Groups.listMyServiceRequirements @guest
            // Given "Jordan Lee" has a "School" requirement of 40 hours with 30 Approved hours tied to it
            // And "Sam Patel" has a "Court Ordered" requirement of 20 hours
            // And Jordan is signed in to the portal
            // When Jordan opens his required hours
            // Then the answer lists one requirement: kind "School", targetHours 40, and hoursDone 30
            // And Sam's requirement is not in the answer
            // And the call stays within 3 SOQL queries and 0 DML statements
        }
    );

    test.fixme(
        'Make the signed verification letter through the document provider once the hours are met @card:GRP-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:GRP-003 @api @op:Groups.requestVerificationLetter @guest
            // Given "Jordan Lee" has a "School" requirement of 40 hours with 40 Approved hours tied to it
            // And a document provider is installed (a test PW_DocumentProvider that returns a PDF) and named in Portwood Settings, Document Provider
            // And Jordan is signed in to the portal
            // When Jordan asks for the verification letter for that requirement
            // Then a ContentVersion file with the letter exists, linked to the requirement
            // And the requirement's Letter File ID is that file and its Status is "Met"
            // And the answer's requirement has status "Met", letterReady true, and no letter link
            // And the answer's letter has a fileName ending in ".pdf", mimeType "application/pdf", and the PDF as contentBase64
            // And asking again returns the same file without making a new one
            // And the call stays within 5 SOQL queries and 2 DML statements
        }
    );

    test.fixme(
        'Request verification letter is refused: The letter is ready only after the hours are met and approved @card:GRP-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:GRP-003 @api @op:Groups.requestVerificationLetter @guest @negative
            // Given "Jordan Lee" has a "School" requirement of 40 hours with 30 Approved hours and 10 Pending hours tied to it
            // And a document provider is installed
            // And Jordan is signed in to the portal
            // When Jordan asks for the verification letter for that requirement
            // Then the call is refused with "PW_Error_Grp_No_Letter_Yet" and status 400
            // And no ContentVersion is created
            // And the requirement's Letter File ID stays blank
        }
    );

    test.fixme(
        'Request verification letter is refused when no document provider is installed @card:GRP-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:GRP-003 @api @op:Groups.requestVerificationLetter @guest @negative
            // Given "Jordan Lee" has a "School" requirement of 40 hours with 40 Approved hours tied to it
            // And Portwood Settings has a blank Document Provider, so letters are off
            // And Jordan is signed in to the portal
            // When Jordan asks for the verification letter for that requirement
            // Then the call is refused with "PW_Error_Rec_No_Document_Provider" and status 400
            // And no ContentVersion is created
        }
    );

    test.fixme(
        'Request verification letter is refused for a requirement that was removed @card:GRP-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:GRP-003 @api @op:Groups.requestVerificationLetter @guest @negative
            // Given "Jordan Lee" had a requirement that was deleted
            // And Jordan is signed in to the portal
            // When Jordan asks for the verification letter for that requirement
            // Then the call is refused with "PW_Error_Not_Found" and status 404
        }
    );

    test.fixme(
        "A volunteer cannot ask for the letter on someone else's requirement @card:GRP-003",
        { tag: '@api' },
        async () => {
            // Tags: @card:GRP-003 @api @op:Groups.requestVerificationLetter @guest @negative @security
            // Given "Sam Patel" has a "Court Ordered" requirement of 20 hours with 20 Approved hours
            // And a document provider is installed
            // And "Jordan Lee" is signed in to the portal
            // When Jordan asks for the verification letter for Sam's requirement
            // Then the call is refused with "PW_Error_Not_Authorized" and status 400
            // And no ContentVersion is created
            // And Sam's requirement is unchanged
        }
    );

    test.fixme(
        'Groups requirements refuses a missing, expired, or forged session @card:GRP-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:GRP-003 @api @op:Groups.listMyServiceRequirements @op:Groups.requestVerificationLetter @guest @negative @security
            // Given "Jordan Lee" has a "School" requirement of 40 hours with 40 Approved hours
            // And Jordan has a portal session that has expired, one that was revoked, and one with only the lead scope
            // When each of listMyServiceRequirements and requestVerificationLetter is called with each of these sessions
            //   | session                          |
            //   | none                             |
            //   | blank                            |
            //   | Jordan's expired session         |
            //   | Jordan's revoked session         |
            //   | a forged session key             |
            //   | a session without the self scope |
            // Then every call is refused with "PW_Error_Not_Authorized" and status 401
            // And no query runs before the refusal
            // And no ContentVersion is created
        }
    );
    test.fixme(
        'A letter asked for twice through the real portal site is saved once @card:GRP-003',
        { tag: '@api' },
        async () => {
            // Given a volunteer "Ava Reed" with a portal session and a requirement whose hours are met and approved
            // And a document provider is installed
            // When Ava asks for the verification letter through the real portal site (the site's address and its API path)
            // Then the answer is HTTP 200 with the letter
            // When Ava asks for it again the same way
            // Then the answer is HTTP 200 with the letter, and the requirement still has exactly one letter file
        }
    );
});
