// Regression script for INT-003 (UI, through the screens): Build a sign-up form.
// Skeleton written by tools/generators/regression from the @card:INT-003 scenarios in
// score/acceptance/int.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('INT-003 Build a sign-up form', () => {
    test.fixme('An admin publishes a form with five questions @card:INT-003', { tag: '@ui' }, async () => {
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

    test.fixme('A form question mapped to email is required @card:INT-003', { tag: '@ui' }, async () => {
        // Tags: @card:INT-003 @ui @op:Intake.listForms @op:Intake.publishForm @op:Intake.saveFormDraft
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
        // When "Andy Admin" adds a question in the form builder that maps to Contact field "Email"
        // Then the Required switch for that question is on and cannot be turned off
        // And the hint says every form needs an email
    });

    test.fixme('The published form shows on the portal @card:INT-003', { tag: '@ui' }, async () => {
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

    test.fixme(
        'The form builder wizard reaches Publish with required answers and the blue button only @card:INT-003',
        { tag: '@ui' },
        async () => {
            // Tags: @card:INT-003 @ui @op:Intake.saveFormDraft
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
            // When "Andy Admin" starts a new form, fills only the required answers, and clicks only the blue button
            // Then the wizard reaches Publish
            // And Intake.saveFormDraft was called
        }
    );

    test.fixme('Stop saves a form builder draft that can be resumed @card:INT-003', { tag: '@ui' }, async () => {
        // Tags: @card:INT-003 @ui @op:Intake.listForms @op:Intake.publishForm @op:Intake.saveFormDraft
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
        // When "Andy Admin" starts a new form named "Half Done", answers two steps, clicks Stop, and reopens the form builder
        // Then the wizard resumes "Half Done" at the step where Stop was clicked
        // And Back on each step is a plain link
    });

    test.fixme('The form builder shows refusals in plain words on the step @card:INT-003', { tag: '@ui' }, async () => {
        // Tags: @card:INT-003 @ui @op:Intake.publishForm @op:Intake.saveFormDraft @negative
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
        //   | operation     | labelKey                   | message                                                                   |
        //   | saveFormDraft | PW_Error_Validation        | Something needs a fix. Check the answers marked in red.                   |
        //   | saveFormDraft | PW_Error_Int_Slug_Taken    | Another form already uses that web address. Pick a different one.         |
        //   | saveFormDraft | PW_Error_Int_Bad_Field_Map | That question points at a field Portwood can't fill. Pick another field.  |
        //   | publishForm   | PW_Error_Not_Found         | We couldn't find that. It may have been removed.                          |
        // And Intake.the case's operation is set to fail with the case's labelKey
        // When "Andy Admin" reaches the step that calls the case's operation
        // Then the step shows the case's message
    });

    test.fixme('The forms list stays usable with 200 forms @card:INT-003', { tag: '@ui' }, async () => {
        // Tags: @card:INT-003 @ui @op:Intake.listForms @bulk @a11y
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
        // And Intake.listForms returns 200 forms
        // When "Andy Admin" opens the Console at "#/forms"
        // Then the list is paged, sorted, and every row is reachable by keyboard
        // And axe finds no WCAG 2.1 AA violations
    });
});
