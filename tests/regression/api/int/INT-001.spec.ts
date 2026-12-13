// Regression script for INT-001 (API, through the Apex REST resources): Intake service: forms.
// Skeleton written by tools/generators/regression from the @card:INT-001 scenarios in
// score/acceptance/int.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('INT-001 Intake service: forms', () => {
    test.fixme(
        'Read an active form by its web address, for the public Apply page @card:INT-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:INT-001 @api @op:Intake.getPublicForm @public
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
            // And nobody is signed in to the portal
            // When the visitor posts to portwood/v1/intake/getPublicForm with:
            //   """json
            //   { "slug": "volunteer-with-us" }
            //   """
            // Then the answer is HTTP 200 with an IntakeFormView whose name is "Volunteer With Us" and active is true
            // And the questions come back in Order 1, 2, 3 with their labels, types, and required flags
            // And the answer holds only the IntakeFormView fields: no owner, no Contact data, no other record fields
        }
    );

    test.fixme(
        'Get public form is refused: This form is not taking applications right now @card:INT-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:INT-001 @api @op:Intake.getPublicForm @public @negative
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
            // And an Intake Form "Old Form" with Public URL Slug "old-form" and Active false
            // When the visitor posts to portwood/v1/intake/getPublicForm with slug "old-form"
            // Then the answer is HTTP 400 with label key "PW_Error_Int_Form_Closed"
        }
    );

    test.fixme('An unknown web address gets the same closed-form answer @card:INT-001', { tag: '@api' }, async () => {
        // Tags: @card:INT-001 @api @op:Intake.getPublicForm @public @negative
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
        // When the visitor posts to portwood/v1/intake/getPublicForm with slug "no-such-form"
        // Then the answer is HTTP 400 with label key "PW_Error_Int_Form_Closed"
    });

    test.fixme(
        'Get public form stays within budget with 200 questions on file @card:INT-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:INT-001 @api @op:Intake.getPublicForm @public @bulk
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
            // And Intake Form "Volunteer With Us" has 200 Form Questions
            // When the visitor posts to portwood/v1/intake/getPublicForm with slug "volunteer-with-us"
            // Then the call uses at most 2 SOQL queries, 0 DML statements, and 300 ms of CPU
            // And the answer has 200 questions in Order
        }
    );

    test.fixme('List forms for the Form Builder @card:INT-001', { tag: '@api' }, async () => {
        // Tags: @card:INT-001 @api @op:Intake.listForms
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
        // And an Intake Form "Event Helpers" with Public URL Slug "event-helpers" and Active false
        // When "Andy Admin" calls Intake.listForms
        // Then the call succeeds and returns IntakeFormViews for "Volunteer With Us" and "Event Helpers"
        // And "Volunteer With Us" comes back with 3 questions and active true
    });

    test.fixme('List forms runs in user mode @card:INT-001', { tag: '@api' }, async () => {
        // Tags: @card:INT-001 @api @op:Intake.listForms @negative @security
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
        // When "Una Unlisted" calls Intake.listForms
        // Then the call returns no forms, or is refused
    });

    test.fixme('Save a form and its questions from the Form Builder @card:INT-001', { tag: '@api' }, async () => {
        // Tags: @card:INT-001 @api @op:Intake.saveFormDraft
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
        // When "Andy Admin" calls Intake.saveFormDraft with:
        //   """json
        //   {
        //     "draft": {
        //       "name": "Tutor Application",
        //       "slug": "tutor-application",
        //       "programId": "{Program Food Bank}",
        //       "autoApprove": false,
        //       "questions": [
        //         { "label": "Subjects you can teach", "questionType": "Multi-Select", "required": true, "sortOrder": 1, "options": ["Math", "Reading", "Science"] },
        //         { "label": "Your phone", "questionType": "Phone", "required": false, "sortOrder": 2, "options": [], "mapsToField": "MobilePhone" }
        //       ]
        //     }
        //   }
        //   """
        // Then the call succeeds and returns an IntakeFormView with a formId, slug "tutor-application", and active false
        // And one Intake Form "Tutor Application" is saved with Public URL Slug "tutor-application" and Active false
        // And it has 2 Form Questions, the second with Maps To Contact Field "MobilePhone"
    });

    test.fixme(
        'Save form draft is refused: Another form already uses that web address. Pick a different one @card:INT-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:INT-001 @api @op:Intake.saveFormDraft @negative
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
            // When "Andy Admin" calls Intake.saveFormDraft with a new form named "Copy Form" and slug "volunteer-with-us"
            // Then the call is refused with "PW_Error_Int_Slug_Taken"
            // And no Intake Form "Copy Form" is saved
        }
    );

    test.fixme(
        'Save form draft is refused when a question maps to a field Portwood cannot fill @card:INT-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:INT-001 @api @op:Intake.saveFormDraft @negative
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
            // When "Andy Admin" calls Intake.saveFormDraft with a new form whose question maps to field "OwnerId"
            // Then the call is refused with "PW_Error_Int_Bad_Field_Map"
            // And no Intake Form is saved
        }
    );

    test.fixme('Save form draft is refused when the draft is not complete @card:INT-001', { tag: '@api' }, async () => {
        // Tags: @card:INT-001 @api @op:Intake.saveFormDraft @negative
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
        //   | problem                                      |
        //   | the name is blank                            |
        //   | the slug is "Has Spaces And CAPS!"           |
        //   | a Picklist question has no options           |
        // When "Andy Admin" calls Intake.saveFormDraft with a new form where the case's problem
        // Then the call is refused with "PW_Error_Validation"
    });

    test.fixme('Make a form live at its public web address @card:INT-001', { tag: '@api' }, async () => {
        // Tags: @card:INT-001 @api @op:Intake.getPublicForm @op:Intake.publishForm @public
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
        // And an Intake Form "Event Helpers" with Public URL Slug "event-helpers", Active false, and 2 Form Questions
        // When "Andy Admin" calls Intake.publishForm with the Id of Intake Form "Event Helpers"
        // Then the call succeeds and returns an IntakeFormView with active true
        // And Intake Form "Event Helpers" has Active true
        // And the visitor can read it through portwood/v1/intake/getPublicForm with slug "event-helpers"
    });

    test.fixme('Publish form is refused for a form that does not exist @card:INT-001', { tag: '@api' }, async () => {
        // Tags: @card:INT-001 @api @op:Intake.publishForm @negative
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
        // When "Andy Admin" calls Intake.publishForm with the Id of a deleted Intake Form
        // Then the call is refused with "PW_Error_Not_Found"
    });
});
