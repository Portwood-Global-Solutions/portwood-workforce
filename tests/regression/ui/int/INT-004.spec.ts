// Regression script for INT-004 (UI, through the screens): Review new applications.
// Skeleton written by tools/generators/regression from the @card:INT-004 scenarios in
// score/acceptance/int.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('INT-004 Review new applications', () => {
    test.fixme(
        'A coordinator approves three applications and screening starts @card:INT-004',
        { tag: '@ui' },
        async () => {
            // Tags: @card:INT-004 @api @ui @op:Intake.decideApplications @op:Intake.getApplicationDetail @op:Intake.listReviewQueue @op:Intake.submitPaperApplication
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
            // And "Casey Coordinator" is signed in to the Console
            // When "Casey Coordinator" opens the Console at "#/applications", checks all 3, clicks Approve, and confirms on the review step
            // Then the queue no longer shows the 3 applications
            // And each Application has Status "Approved"
            // And each applicant has Screening Progress records for "Food Bank Basics"
        }
    );

    test.fixme('A declined application needs a reason @card:INT-004', { tag: '@ui' }, async () => {
        // Tags: @card:INT-004 @api @ui @op:Intake.decideApplications @op:Intake.getApplicationDetail @op:Intake.listReviewQueue @op:Intake.submitPaperApplication @negative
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
        // And "Casey Coordinator" is signed in to the Console
        // When "Casey Coordinator" opens the application from "Ava Reed" at "#/applications", clicks Decline, and leaves the reason blank
        // Then the step says "Say why you are declining. We use it to tell them kindly." and the blue button does not finish
        // And the Application from "Ava Reed" still has Status "Submitted"
    });

    test.fixme(
        'A paper application is entered and matched to an existing Contact @card:INT-004',
        { tag: '@ui' },
        async () => {
            // Tags: @card:INT-004 @api @ui @op:Intake.decideApplications @op:Intake.getApplicationDetail @op:Intake.listReviewQueue @op:Intake.submitPaperApplication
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
            // And "Casey Coordinator" is signed in to the Console
            // When "Casey Coordinator" opens the Console at "#/applications", starts Enter a paper application for "Volunteer With Us", types "Ava Reed" and "ava.reed@example.org" with every required answer, and clicks the blue button
            // Then the new Application is linked to the existing Contact "Ava Reed"
            // And the screen shows it matched an existing person
            // And no second Contact "Ava Reed" is saved
        }
    );

    test.fixme('The review queue shows refusals in plain words on the step @card:INT-004', { tag: '@ui' }, async () => {
        // Tags: @card:INT-004 @ui @op:Intake.decideApplications @op:Intake.getApplicationDetail @op:Intake.listReviewQueue @op:Intake.submitPaperApplication @negative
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
        //   | operation              | labelKey                     | message                                                     |
        //   | listReviewQueue        | PW_Error_Validation          | Something needs a fix. Check the answers marked in red.     |
        //   | getApplicationDetail   | PW_Error_Not_Found           | We couldn't find that. It may have been removed.            |
        //   | decideApplications     | PW_Error_Too_Many            | That is too many at once. Pick 200 or fewer and try again.  |
        //   | decideApplications     | PW_Error_Int_Already_Decided | Someone already decided this application.                   |
        //   | submitPaperApplication | PW_Error_Int_Required_Answer | Answer every question marked Required.                      |
        // And Intake.the case's operation is set to fail with the case's labelKey
        // When "Casey Coordinator" runs the step on "#/applications" that calls the case's operation
        // Then the step shows the case's message
    });

    test.fixme('The review queue stays usable with 200 applications @card:INT-004', { tag: '@ui' }, async () => {
        // Tags: @card:INT-004 @ui @op:Intake.listReviewQueue @bulk @a11y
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
        // And Intake.listReviewQueue returns 200 applications
        // When "Casey Coordinator" opens the Console at "#/applications"
        // Then the list is paged, sorted by Submitted On, and every row is reachable by keyboard
        // And axe finds no WCAG 2.1 AA violations
    });

    test.fixme('Possible duplicates say why in plain words @card:INT-004', { tag: '@ui' }, async () => {
        // Tags: @card:INT-004 @ui @op:Intake.getApplicationDetail
        // Given a coordinator
        // And an application from "Sam Lee" with a possible duplicate "Samuel Lee" who has the same phone number
        // When the coordinator opens the application in Application Review
        // Then the duplicate's reason shows the words of its review-queue label for phone, such as "Same phone number"
        // And no reason shows a bare key such as "phone"
    });
});
