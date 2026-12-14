// Regression script for INT-005 (UI, through the screens): Apply to volunteer.
// Skeleton written by tools/generators/regression from the @card:INT-005 scenarios in
// score/acceptance/int.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('INT-005 Apply to volunteer', () => {
    test.fixme('A new person applies and gets a thank-you @card:INT-005', { tag: '@ui' }, async () => {
        // Tags: @card:INT-005 @api @ui @op:Intake.getPublicForm @op:Intake.submitApplication @public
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
        // When the visitor opens the portal at "#/apply/volunteer-with-us", fills in "Eve Park", "eve.park@example.org", and every required answer, and clicks the blue button
        // Then the page shows the form's thank-you message
        // And one Application from a Contact with Email "eve.park@example.org" is saved with Status "Submitted"
        // And no request on the page sent a session field
    });

    test.fixme('A missing required answer is shown on the step @card:INT-005', { tag: '@ui' }, async () => {
        // Tags: @card:INT-005 @ui @op:Intake.getPublicForm @op:Intake.submitApplication @public @negative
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
        // When the visitor opens the portal at "#/apply/volunteer-with-us", leaves "Why do you want to help?" blank, and clicks the blue button
        // Then that step shows "Answer every question marked Required." next to the question
        // And the visitor's other answers are kept
    });

    test.fixme('Too many tries from one place are slowed down @card:INT-005', { tag: '@ui' }, async () => {
        // Tags: @card:INT-005 @api @ui @op:Intake.getPublicForm @op:Intake.submitApplication @public @negative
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
        // And the visitor's IP is already at the application rate limit
        // When the visitor opens the portal at "#/apply/volunteer-with-us" and submits a complete application
        // Then the page shows "Too many tries. Wait a few minutes, then try again."
        // And no new Application is saved
    });

    test.fixme('The Apply page shows refusals in plain words on the step @card:INT-005', { tag: '@ui' }, async () => {
        // Tags: @card:INT-005 @ui @op:Intake.getPublicForm @op:Intake.submitApplication @public @negative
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
        //   | operation         | labelKey                     | message                                                  |
        //   | getPublicForm     | PW_Error_Int_Form_Closed     | This form is not taking applications right now.          |
        //   | submitApplication | PW_Error_Validation          | Something needs a fix. Check the answers marked in red.  |
        //   | submitApplication | PW_Error_Int_Required_Answer | Answer every question marked Required.                   |
        // And Intake.the case's operation is set to fail with the case's labelKey
        // When the visitor opens the portal at "#/apply/volunteer-with-us" and submits a complete application
        // Then the page shows the case's message
    });

    test.fixme('The Apply page works on a small screen and by keyboard @card:INT-005', { tag: '@ui' }, async () => {
        // Tags: @card:INT-005 @ui @op:Intake.getPublicForm @op:Intake.submitApplication @public @a11y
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
        // When the visitor opens "#/apply/volunteer-with-us" at 320 px wide with the browser zoomed to 200% and uses only the keyboard
        // Then every control is reachable with visible focus and nothing is cut off
        // And axe finds no WCAG 2.1 AA violations
    });

    test.fixme('The thank-you shows words, never a label key @card:INT-005', { tag: '@ui' }, async () => {
        // Tags: @card:INT-005 @ui @op:Intake.submitApplication
        // Given a published form "Warehouse helpers" with no Confirmation Message
        // And a published form "Event day helpers" whose Confirmation Message is "See you Saturday!"
        // When a new person sends "Warehouse helpers"
        // Then the page shows the words of the apply.received label, not the key
        // And sending "Event day helpers" shows "See you Saturday!"
    });
});
