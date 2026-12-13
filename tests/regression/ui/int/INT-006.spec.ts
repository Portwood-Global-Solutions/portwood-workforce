// Regression script for INT-006 (UI, through the screens): Decide an application from its record.
// Skeleton written by tools/generators/regression from the @card:INT-006 scenarios in
// score/acceptance/int.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('INT-006 Decide an application from its record', () => {
    test.fixme('A coordinator approves from the record page @card:INT-006', { tag: '@ui' }, async () => {
        // Tags: @card:INT-006 @api @ui @op:Intake.decideApplications @op:Intake.getApplicationDetail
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
        // And "Casey Coordinator" is signed in to Salesforce
        // When "Casey Coordinator" opens the Application from the Applications list view and clicks Approve in the review card
        // Then the card shows the Application as Approved
        // And the Application has Status "Approved" and a welcome Message is logged for "Ava Reed"
    });

    test.fixme('Decline needs a reason @card:INT-006', { tag: '@ui' }, async () => {
        // Tags: @card:INT-006 @api @ui @op:Intake.decideApplications @op:Intake.getApplicationDetail @negative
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
        // When "Casey Coordinator" opens the Application, clicks Decline in the review card, and saves with no reason
        // Then the card shows "Say why you are declining. We use it to tell them kindly."
        // And the Application still has Status "Submitted"
    });

    test.fixme('Answers show in form order @card:INT-006', { tag: '@ui' }, async () => {
        // Tags: @card:INT-006 @ui @op:Intake.decideApplications @op:Intake.getApplicationDetail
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
        // And an Application from "Ava Reed" with answers to all 3 Form Questions of "Volunteer With Us"
        // When "Casey Coordinator" opens the Application
        // Then the review card lists "Why do you want to help?", "Your birthday", and "Days you can come" in that order with their answers
    });

    test.fixme('The application card shows refusals in plain words @card:INT-006', { tag: '@ui' }, async () => {
        // Tags: @card:INT-006 @ui @op:Intake.decideApplications @op:Intake.getApplicationDetail @negative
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
        //   | operation            | labelKey                     | message                                                     |
        //   | getApplicationDetail | PW_Error_Not_Found           | We couldn't find that. It may have been removed.            |
        //   | decideApplications   | PW_Error_Too_Many            | That is too many at once. Pick 200 or fewer and try again.  |
        //   | decideApplications   | PW_Error_Int_Already_Decided | Someone already decided this application.                   |
        // And the Apex call the case's operation is set to fail with the case's labelKey
        // When "Casey Coordinator" opens the Application and uses the review card
        // Then the card shows the case's message
    });

    test.fixme('The application card pages 200 decision results @card:INT-006', { tag: '@ui' }, async () => {
        // Tags: @card:INT-006 @ui @op:Intake.decideApplications @op:Intake.getApplicationDetail @bulk @a11y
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
        // And decideApplications returns 200 RecordResults
        // When the review card shows the results
        // Then the results are paged and every row is reachable by keyboard
    });

    test.fixme(
        'The application card links to the Console and passes accessibility checks @card:INT-006',
        { tag: '@ui' },
        async () => {
            // Tags: @card:INT-006 @ui @op:Intake.decideApplications @op:Intake.getApplicationDetail @a11y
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
            // When "Casey Coordinator" opens the Application
            // Then the "Open in Console" link points at "#/applications" for that Application
            // And the card is usable by keyboard only and the sa11y check finds no violations
        }
    );
});
