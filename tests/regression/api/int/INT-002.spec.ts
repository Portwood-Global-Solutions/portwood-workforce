// Regression script for INT-002 (API, through the Apex REST resources): Intake service: applications.
// Skeleton written by tools/generators/regression from the @card:INT-002 scenarios in
// score/acceptance/int.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('INT-002 Intake service: applications', () => {
    test.fixme(
        'Take a public application; match or create the Contact; the answer is the same for known and unknown emails @card:INT-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:INT-002 @api @op:Intake.submitApplication @public
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And an Intake Form "Volunteer With Us" with:
            //   | field                              | value                 |
            //   | Purpose (PW_Purpose__c)            | Volunteer Application |
            //   | Program (PW_Program__c)            | Food Bank             |
            //   | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
            //   | Active (PW_Active__c)              | true                  |
            // And Intake Form "Volunteer With Us" has these Form Questions:
            //   | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
            //   | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
            //   | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
            //   | 3     | Days you can come              | Multi-Select                    | false    |                                             |
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a staff user "Andy Admin" with the "Portwood Admin" permission set group
            // And a Contact "Ava Reed" with Email "ava.reed@example.org"
            // And nobody is signed in to the portal
            // When the visitor posts to portwood/v1/intake/submitApplication twice, once for "ava.reed@example.org" and once for the unknown "new.person@example.org", each with every required answer, an empty honeypot, and startedAt 2 minutes ago
            // Then both answers are HTTP 200 with the same SubmitResult: accepted true and the same messageKey
            // And both answers take about the same time
            // And the Application for "ava.reed@example.org" is linked to the existing Contact "Ava Reed" and no second "Ava Reed" Contact exists
            // And a new Contact with Email "new.person@example.org" and Volunteer Status "Applicant" is saved with its own Application
            // And each Application (PW_Application__c) has Status "Submitted", Source "Portal", Intake Form "Volunteer With Us", and 1 Application Answer for "Why do you want to help?"
            // And an "Application Submitted" event (PW_Application_Submitted__e) is published for each Application
        }
    );

    test.fixme(
        'A public application with a new email and a known name and phone makes a new, flagged Contact @card:INT-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:INT-002 @api @op:Intake.submitApplication @public
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And an Intake Form "Volunteer With Us" with:
            //   | field                              | value                 |
            //   | Purpose (PW_Purpose__c)            | Volunteer Application |
            //   | Program (PW_Program__c)            | Food Bank             |
            //   | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
            //   | Active (PW_Active__c)              | true                  |
            // And Intake Form "Volunteer With Us" has these Form Questions:
            //   | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
            //   | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
            //   | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
            //   | 3     | Days you can come              | Multi-Select                    | false    |                                             |
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a staff user "Andy Admin" with the "Portwood Admin" permission set group
            // And a Contact "Ben Ortiz" with Email "ben@old.example.org" and Phone "555-0100"
            // When the visitor posts to portwood/v1/intake/submitApplication for "Ben Ortiz" with email "ben@new.example.org", phone "555-0100", and every required answer
            // Then the answer is HTTP 200 with accepted true
            // And the Application is linked to a new Contact "Ben Ortiz" with Email "ben@new.example.org", with Possible Duplicate checked and Matched an Existing Person unchecked (A41: the public form links by email only)
            // And the existing Contact "Ben Ortiz" keeps Email "ben@old.example.org" and Phone "555-0100"
        }
    );

    test.fixme('A mapped answer fills the Contact field @card:INT-002', { tag: '@api' }, async () => {
        // Tags: @card:INT-002 @api @op:Intake.submitApplication @public
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And an Intake Form "Volunteer With Us" with:
        //   | field                              | value                 |
        //   | Purpose (PW_Purpose__c)            | Volunteer Application |
        //   | Program (PW_Program__c)            | Food Bank             |
        //   | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
        //   | Active (PW_Active__c)              | true                  |
        // And Intake Form "Volunteer With Us" has these Form Questions:
        //   | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
        //   | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
        //   | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
        //   | 3     | Days you can come              | Multi-Select                    | false    |                                             |
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Andy Admin" with the "Portwood Admin" permission set group
        // When the visitor posts to portwood/v1/intake/submitApplication for "Cy Lane" with "Your birthday" answered "2001-04-09" and every required answer
        // Then the new Contact "Cy Lane" has Birthdate 2001-04-09
    });

    test.fixme(
        'Submit application is refused: Answer every question marked Required @card:INT-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:INT-002 @api @op:Intake.submitApplication @public @negative
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And an Intake Form "Volunteer With Us" with:
            //   | field                              | value                 |
            //   | Purpose (PW_Purpose__c)            | Volunteer Application |
            //   | Program (PW_Program__c)            | Food Bank             |
            //   | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
            //   | Active (PW_Active__c)              | true                  |
            // And Intake Form "Volunteer With Us" has these Form Questions:
            //   | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
            //   | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
            //   | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
            //   | 3     | Days you can come              | Multi-Select                    | false    |                                             |
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a staff user "Andy Admin" with the "Portwood Admin" permission set group
            // When the visitor posts to portwood/v1/intake/submitApplication for "Dee Moss" with no answer to "Why do you want to help?"
            // Then the answer is HTTP 400 with label key "PW_Error_Int_Required_Answer"
            // And no Application and no Contact "Dee Moss" is saved
        }
    );

    test.fixme('Submit application is refused for a closed form @card:INT-002', { tag: '@api' }, async () => {
        // Tags: @card:INT-002 @api @op:Intake.submitApplication @public @negative
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And an Intake Form "Volunteer With Us" with:
        //   | field                              | value                 |
        //   | Purpose (PW_Purpose__c)            | Volunteer Application |
        //   | Program (PW_Program__c)            | Food Bank             |
        //   | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
        //   | Active (PW_Active__c)              | true                  |
        // And Intake Form "Volunteer With Us" has these Form Questions:
        //   | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
        //   | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
        //   | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
        //   | 3     | Days you can come              | Multi-Select                    | false    |                                             |
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Andy Admin" with the "Portwood Admin" permission set group
        // And Intake Form "Volunteer With Us" has Active false
        // When the visitor posts to portwood/v1/intake/submitApplication for "Dee Moss" with form slug "volunteer-with-us"
        // Then the answer is HTTP 400 with label key "PW_Error_Int_Form_Closed"
        // And no Application is saved
    });

    test.fixme(
        'Submit application is refused when the fields are not valid @card:INT-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:INT-002 @api @op:Intake.submitApplication @public @negative
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And an Intake Form "Volunteer With Us" with:
            //   | field                              | value                 |
            //   | Purpose (PW_Purpose__c)            | Volunteer Application |
            //   | Program (PW_Program__c)            | Food Bank             |
            //   | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
            //   | Active (PW_Active__c)              | true                  |
            // And Intake Form "Volunteer With Us" has these Form Questions:
            //   | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
            //   | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
            //   | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
            //   | 3     | Days you can come              | Multi-Select                    | false    |                                             |
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a staff user "Andy Admin" with the "Portwood Admin" permission set group
            // And these cases, each tried on its own:
            //   | problem                                                  |
            //   | email "not-an-email"                                     |
            //   | a firstName 41 characters long                           |
            //   | an answer whose questionId belongs to another Intake Form |
            //   | an unknown field "isAdmin" in the body                   |
            // When the visitor posts to portwood/v1/intake/submitApplication with the case's problem
            // Then the answer is HTTP 400 with label key "PW_Error_Validation"
            // And no Application is saved
        }
    );

    test.fixme(
        'A filled honeypot or a too-fast form gets the normal answer but saves nothing @card:INT-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:INT-002 @api @op:Intake.submitApplication @public
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And an Intake Form "Volunteer With Us" with:
            //   | field                              | value                 |
            //   | Purpose (PW_Purpose__c)            | Volunteer Application |
            //   | Program (PW_Program__c)            | Food Bank             |
            //   | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
            //   | Active (PW_Active__c)              | true                  |
            // And Intake Form "Volunteer With Us" has these Form Questions:
            //   | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
            //   | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
            //   | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
            //   | 3     | Days you can come              | Multi-Select                    | false    |                                             |
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a staff user "Andy Admin" with the "Portwood Admin" permission set group
            // And the Portwood Settings Fastest Human Form is 5 seconds
            // When the visitor posts to portwood/v1/intake/submitApplication once with the honeypot filled in and once with startedAt 1 second ago
            // Then both answers are HTTP 200 with the same SubmitResult a real applicant gets
            // And no Application and no Contact is saved
        }
    );

    test.fixme(
        'Too many applications from one email and address are refused @card:INT-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:INT-002 @api @op:Intake.submitApplication @public @negative @security
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And an Intake Form "Volunteer With Us" with:
            //   | field                              | value                 |
            //   | Purpose (PW_Purpose__c)            | Volunteer Application |
            //   | Program (PW_Program__c)            | Food Bank             |
            //   | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
            //   | Active (PW_Active__c)              | true                  |
            // And Intake Form "Volunteer With Us" has these Form Questions:
            //   | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
            //   | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
            //   | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
            //   | 3     | Days you can come              | Multi-Select                    | false    |                                             |
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a staff user "Andy Admin" with the "Portwood Admin" permission set group
            // And the Portwood Settings Applications per Email per Day is 3
            // And the visitor already submitted 3 applications for "ava.reed@example.org" today from the same IP
            // When the visitor posts to portwood/v1/intake/submitApplication again for "ava.reed@example.org" from the same IP
            // Then the answer is HTTP 429 with label key "PW_Error_Rate_Limited"
            // And no new Application is saved
            // And a Rate Limit Bucket (PW_Rate_Limit_Bucket__c) holds a digest, not the email or the IP
        }
    );

    test.fixme(
        'Submit application stays within budget with 200 Contacts and 100 answers @card:INT-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:INT-002 @api @op:Intake.submitApplication @public @bulk
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And an Intake Form "Volunteer With Us" with:
            //   | field                              | value                 |
            //   | Purpose (PW_Purpose__c)            | Volunteer Application |
            //   | Program (PW_Program__c)            | Food Bank             |
            //   | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
            //   | Active (PW_Active__c)              | true                  |
            // And Intake Form "Volunteer With Us" has these Form Questions:
            //   | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
            //   | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
            //   | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
            //   | 3     | Days you can come              | Multi-Select                    | false    |                                             |
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a staff user "Andy Admin" with the "Portwood Admin" permission set group
            // And 200 Contacts with similar names and phones
            // And Intake Form "Volunteer With Us" has 100 Form Questions
            // When the visitor posts to portwood/v1/intake/submitApplication with 100 answers
            // Then the call uses at most 12 SOQL queries, 7 DML statements, 2000 ms of CPU, and 6000 KB of heap
        }
    );

    test.fixme(
        'Staff type in a paper application; same matching rules, but staff see the duplicates @card:INT-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:INT-002 @api @op:Intake.submitPaperApplication
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And an Intake Form "Volunteer With Us" with:
            //   | field                              | value                 |
            //   | Purpose (PW_Purpose__c)            | Volunteer Application |
            //   | Program (PW_Program__c)            | Food Bank             |
            //   | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
            //   | Active (PW_Active__c)              | true                  |
            // And Intake Form "Volunteer With Us" has these Form Questions:
            //   | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
            //   | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
            //   | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
            //   | 3     | Days you can come              | Multi-Select                    | false    |                                             |
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a staff user "Andy Admin" with the "Portwood Admin" permission set group
            // And a Contact "Ava Reed" with Email "ava.reed@example.org"
            // And a Contact "Ava Reid" with Phone "555-0199"
            // When "Casey Coordinator" calls Intake.submitPaperApplication for "Ava Reed", email "ava.reed@example.org", phone "555-0199", and every required answer
            // Then the call succeeds and returns an ApplicationDetail whose summary contactName is "Ava Reed"
            // And the duplicates list names "Ava Reid" with a matchReason and a score
            // And the Application has Source "Console" and Status "Submitted"
            // And an "Application Submitted" event (PW_Application_Submitted__e) is published
        }
    );

    test.fixme('A paper application is refused without required answers @card:INT-002', { tag: '@api' }, async () => {
        // Tags: @card:INT-002 @api @op:Intake.submitPaperApplication @negative
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And an Intake Form "Volunteer With Us" with:
        //   | field                              | value                 |
        //   | Purpose (PW_Purpose__c)            | Volunteer Application |
        //   | Program (PW_Program__c)            | Food Bank             |
        //   | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
        //   | Active (PW_Active__c)              | true                  |
        // And Intake Form "Volunteer With Us" has these Form Questions:
        //   | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
        //   | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
        //   | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
        //   | 3     | Days you can come              | Multi-Select                    | false    |                                             |
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Andy Admin" with the "Portwood Admin" permission set group
        // When "Casey Coordinator" calls Intake.submitPaperApplication for "Dee Moss" with no answer to "Why do you want to help?"
        // Then the call is refused with "PW_Error_Int_Required_Answer"
    });

    test.fixme('Paper applications run in user mode @card:INT-002', { tag: '@api' }, async () => {
        // Tags: @card:INT-002 @api @op:Intake.submitPaperApplication @negative @security
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And an Intake Form "Volunteer With Us" with:
        //   | field                              | value                 |
        //   | Purpose (PW_Purpose__c)            | Volunteer Application |
        //   | Program (PW_Program__c)            | Food Bank             |
        //   | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
        //   | Active (PW_Active__c)              | true                  |
        // And Intake Form "Volunteer With Us" has these Form Questions:
        //   | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
        //   | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
        //   | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
        //   | 3     | Days you can come              | Multi-Select                    | false    |                                             |
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Andy Admin" with the "Portwood Admin" permission set group
        // And a staff user "Una Unlisted" with no Portwood permission set
        // When "Una Unlisted" calls Intake.submitPaperApplication for "Dee Moss" with every required answer
        // Then the call is refused
        // And no Application is saved
    });

    test.fixme('List applications waiting for a decision @card:INT-002', { tag: '@api' }, async () => {
        // Tags: @card:INT-002 @api @op:Intake.listReviewQueue
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And an Intake Form "Volunteer With Us" with:
        //   | field                              | value                 |
        //   | Purpose (PW_Purpose__c)            | Volunteer Application |
        //   | Program (PW_Program__c)            | Food Bank             |
        //   | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
        //   | Active (PW_Active__c)              | true                  |
        // And Intake Form "Volunteer With Us" has these Form Questions:
        //   | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
        //   | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
        //   | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
        //   | 3     | Days you can come              | Multi-Select                    | false    |                                             |
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Andy Admin" with the "Portwood Admin" permission set group
        // And Applications for Intake Form "Volunteer With Us" with these Statuses:
        //   | Applicant | Status    |
        //   | Ava Reed  | Submitted |
        //   | Ben Ortiz | In Review |
        //   | Cy Lane   | Approved  |
        // When "Casey Coordinator" calls Intake.listReviewQueue with statuses "Submitted" and "In Review"
        // Then the call succeeds and returns ApplicationSummaries for "Ava Reed" and "Ben Ortiz" only, oldest first
    });

    test.fixme(
        'Read one application with its answers and possible duplicate Contacts @card:INT-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:INT-002 @api @op:Intake.getApplicationDetail
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And an Intake Form "Volunteer With Us" with:
            //   | field                              | value                 |
            //   | Purpose (PW_Purpose__c)            | Volunteer Application |
            //   | Program (PW_Program__c)            | Food Bank             |
            //   | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
            //   | Active (PW_Active__c)              | true                  |
            // And Intake Form "Volunteer With Us" has these Form Questions:
            //   | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
            //   | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
            //   | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
            //   | 3     | Days you can come              | Multi-Select                    | false    |                                             |
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a staff user "Andy Admin" with the "Portwood Admin" permission set group
            // And an Application from "Ava Reed" with Possible Duplicate checked and an answer "I like to help" to "Why do you want to help?"
            // And a Contact "Ava Reid" with the same Phone as "Ava Reed"
            // When "Casey Coordinator" calls Intake.getApplicationDetail with that Application's Id
            // Then the call succeeds and returns the answers in Form Question order, the first "I like to help"
            // And the duplicates list names "Ava Reid"
        }
    );

    test.fixme(
        'Get application detail is refused for an Id that is not an application @card:INT-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:INT-002 @api @op:Intake.getApplicationDetail @negative
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And an Intake Form "Volunteer With Us" with:
            //   | field                              | value                 |
            //   | Purpose (PW_Purpose__c)            | Volunteer Application |
            //   | Program (PW_Program__c)            | Food Bank             |
            //   | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
            //   | Active (PW_Active__c)              | true                  |
            // And Intake Form "Volunteer With Us" has these Form Questions:
            //   | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
            //   | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
            //   | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
            //   | 3     | Days you can come              | Multi-Select                    | false    |                                             |
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a staff user "Andy Admin" with the "Portwood Admin" permission set group
            // When "Casey Coordinator" calls Intake.getApplicationDetail with the Id of a deleted Application
            // Then the call is refused with "PW_Error_Not_Found"
        }
    );

    test.fixme(
        'Approve, waitlist, or decline applications; approval queues the welcome email with a magic link @card:INT-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:INT-002 @api @op:Intake.decideApplications @security
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And an Intake Form "Volunteer With Us" with:
            //   | field                              | value                 |
            //   | Purpose (PW_Purpose__c)            | Volunteer Application |
            //   | Program (PW_Program__c)            | Food Bank             |
            //   | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
            //   | Active (PW_Active__c)              | true                  |
            // And Intake Form "Volunteer With Us" has these Form Questions:
            //   | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
            //   | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
            //   | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
            //   | 3     | Days you can come              | Multi-Select                    | false    |                                             |
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a staff user "Andy Admin" with the "Portwood Admin" permission set group
            // And 3 Applications with Status "Submitted" for Intake Form "Volunteer With Us"
            // And a Screening Plan "Food Bank Basics" for Program "Food Bank"
            // When "Casey Coordinator" calls Intake.decideApplications with:
            //   """json
            //   { "decision": { "applicationIds": ["{all 3}"], "outcome": "Approved", "note": "Welcome aboard." } }
            //   """
            // Then the call returns 3 RecordResults, each with success true
            // And each Application has Status "Approved", Reviewer "Casey Coordinator", and Reviewed On today
            // And each applicant has Screening Progress records for the steps of "Food Bank Basics"
            // And each applicant has Volunteer Status "Active"
            // And a welcome Message with template "PW_Application_Approved" is logged for each applicant, with a magic link to the portal from PortalIdentity.issueWelcomeLinks
            // And the magic link carries its key after "#" and the key is stored only as a digest
            // And Intake wrote no Login Challenge or Portal Session record itself
        }
    );

    test.fixme('Waitlisting and declining save the outcome and the note @card:INT-002', { tag: '@api' }, async () => {
        // Tags: @card:INT-002 @api @op:Intake.decideApplications
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And an Intake Form "Volunteer With Us" with:
        //   | field                              | value                 |
        //   | Purpose (PW_Purpose__c)            | Volunteer Application |
        //   | Program (PW_Program__c)            | Food Bank             |
        //   | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
        //   | Active (PW_Active__c)              | true                  |
        // And Intake Form "Volunteer With Us" has these Form Questions:
        //   | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
        //   | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
        //   | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
        //   | 3     | Days you can come              | Multi-Select                    | false    |                                             |
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Andy Admin" with the "Portwood Admin" permission set group
        // And an Application "A1" and an Application "A2" with Status "Submitted"
        // When "Casey Coordinator" calls Intake.decideApplications for "A1" with outcome "Waitlisted" and for "A2" with outcome "Declined" and note "No openings this season"
        // Then Application "A1" has Status "Waitlisted"
        // And Application "A2" has Status "Declined" and Decision Note "No openings this season"
        // And no welcome Message is logged for either applicant
    });

    test.fixme(
        'Decide applications is refused when a decline has no reason @card:INT-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:INT-002 @api @op:Intake.decideApplications @negative
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And an Intake Form "Volunteer With Us" with:
            //   | field                              | value                 |
            //   | Purpose (PW_Purpose__c)            | Volunteer Application |
            //   | Program (PW_Program__c)            | Food Bank             |
            //   | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
            //   | Active (PW_Active__c)              | true                  |
            // And Intake Form "Volunteer With Us" has these Form Questions:
            //   | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
            //   | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
            //   | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
            //   | 3     | Days you can come              | Multi-Select                    | false    |                                             |
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a staff user "Andy Admin" with the "Portwood Admin" permission set group
            // And an Application from "Ava Reed" with Status "Submitted"
            // When "Casey Coordinator" calls Intake.decideApplications to decline the Application from "Ava Reed" with no note
            // Then the call is refused with "PW_Error_Int_Needs_Reason"
            // And the Application from "Ava Reed" still has Status "Submitted"
        }
    );

    test.fixme(
        'Decide applications is refused: Someone already decided this application @card:INT-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:INT-002 @api @op:Intake.decideApplications @negative
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And an Intake Form "Volunteer With Us" with:
            //   | field                              | value                 |
            //   | Purpose (PW_Purpose__c)            | Volunteer Application |
            //   | Program (PW_Program__c)            | Food Bank             |
            //   | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
            //   | Active (PW_Active__c)              | true                  |
            // And Intake Form "Volunteer With Us" has these Form Questions:
            //   | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
            //   | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
            //   | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
            //   | 3     | Days you can come              | Multi-Select                    | false    |                                             |
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a staff user "Andy Admin" with the "Portwood Admin" permission set group
            // And an Application "A1" with Status "Approved" and an Application "A2" with Status "Submitted"
            // When "Casey Coordinator" calls Intake.decideApplications for "A1" and "A2" with outcome "Declined"
            // Then the RecordResult for "A1" has success false and errorKey "PW_Error_Int_Already_Decided"
            // And the RecordResult for "A2" has success true
            // And Application "A1" still has Status "Approved"
        }
    );

    test.fixme('Deciding more than 200 applications at once is refused @card:INT-002', { tag: '@api' }, async () => {
        // Tags: @card:INT-002 @api @op:Intake.decideApplications @negative
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And an Intake Form "Volunteer With Us" with:
        //   | field                              | value                 |
        //   | Purpose (PW_Purpose__c)            | Volunteer Application |
        //   | Program (PW_Program__c)            | Food Bank             |
        //   | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
        //   | Active (PW_Active__c)              | true                  |
        // And Intake Form "Volunteer With Us" has these Form Questions:
        //   | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
        //   | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
        //   | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
        //   | 3     | Days you can come              | Multi-Select                    | false    |                                             |
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Andy Admin" with the "Portwood Admin" permission set group
        // And 201 Applications with Status "Submitted"
        // When "Casey Coordinator" calls Intake.decideApplications for all 201 with outcome "Approved"
        // Then the call is refused with "PW_Error_Too_Many"
        // And no Application changes
    });

    test.fixme('Approve 200 applications in one call @card:INT-002', { tag: '@api' }, async () => {
        // Tags: @card:INT-002 @api @op:Intake.decideApplications @bulk
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And an Intake Form "Volunteer With Us" with:
        //   | field                              | value                 |
        //   | Purpose (PW_Purpose__c)            | Volunteer Application |
        //   | Program (PW_Program__c)            | Food Bank             |
        //   | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
        //   | Active (PW_Active__c)              | true                  |
        // And Intake Form "Volunteer With Us" has these Form Questions:
        //   | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
        //   | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
        //   | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
        //   | 3     | Days you can come              | Multi-Select                    | false    |                                             |
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Andy Admin" with the "Portwood Admin" permission set group
        // And 200 Applications with Status "Submitted"
        // When "Casey Coordinator" calls Intake.decideApplications for all 200 with outcome "Approved"
        // Then the call uses at most 6 SOQL queries, 3 DML statements, and 3000 ms of CPU
        // And 200 welcome Messages are logged
    });

    test.fixme(
        'A question can map only to the Contact fields Portwood fills @card:INT-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:INT-002 @api @negative @security
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And an Intake Form "Volunteer With Us" with:
            //   | field                              | value                 |
            //   | Purpose (PW_Purpose__c)            | Volunteer Application |
            //   | Program (PW_Program__c)            | Food Bank             |
            //   | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
            //   | Active (PW_Active__c)              | true                  |
            // And a staff user "Andy Admin" with the "Portwood Admin" permission set group
            // When "Andy Admin" saves a Form Question on "Volunteer With Us" straight to the record with Maps To Contact Field "OwnerId"
            // Then the save is refused with INVALID_OR_NULL_FOR_RESTRICTED_PICKLIST
            // And Intake Form "Volunteer With Us" has no Form Questions
            // When "Andy Admin" saves a Form Question on "Volunteer With Us" straight to the record with Maps To Contact Field "MobilePhone"
            // Then the Form Question is saved
        }
    );
});
