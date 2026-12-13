// Regression script for INT-003 (API, through the Apex REST resources): Build a sign-up form.
// Skeleton written by tools/generators/regression from the @card:INT-003 scenarios in
// score/acceptance/int.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('INT-003 Build a sign-up form', () => {
    test.fixme('An admin publishes a form with five questions @card:INT-003', { tag: '@api' }, async () => {
        // Tags: @card:INT-003 @api @ui @op:Intake.listForms @op:Intake.publishForm @op:Intake.saveFormDraft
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
        // And "Andy Admin" is signed in to the Console
        // When "Andy Admin" opens the Console at "#/forms", starts a new form named "Spring Helpers" with web address "spring-helpers", adds five questions, and clicks the blue button through to Publish
        // Then the review step listed all five questions before Publish
        // And Intake Form "Spring Helpers" is saved with Active true and 5 Form Questions in the order entered
    });

    test.fixme('The published form shows on the portal @card:INT-003', { tag: '@api' }, async () => {
        // Tags: @card:INT-003 @api @ui @op:Intake.listForms @op:Intake.publishForm @op:Intake.saveFormDraft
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
        // And "Andy Admin" published Intake Form "Spring Helpers" with web address "spring-helpers" from the form builder
        // When a visitor opens the portal at "#/apply/spring-helpers"
        // Then the Apply page shows "Spring Helpers" with its five questions in order
    });
});
