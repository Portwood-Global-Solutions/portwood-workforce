// Regression script for INT-004 (API, through the Apex REST resources): Review new applications.
// Skeleton written by tools/generators/regression from the @card:INT-004 scenarios in
// score/acceptance/int.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('INT-004 Review new applications', () => {
    test.fixme(
        'A coordinator approves three applications and screening starts @card:INT-004',
        { tag: '@api' },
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

    test.fixme('A declined application needs a reason @card:INT-004', { tag: '@api' }, async () => {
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
        { tag: '@api' },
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
});
