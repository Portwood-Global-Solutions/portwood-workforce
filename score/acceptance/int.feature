# Acceptance scenarios for the Intake module (INT).
# Contract: score/contracts/intake.yaml. Cards: score/tasks/int.yaml.
# Tags and step conventions: score/acceptance/README.md.

@module:int
Feature: Application forms, applications, and review
  An admin builds an application form and publishes it at a web address. Anyone can apply there
  without signing in; Portwood matches the applicant to an existing Contact by email, then by name
  and phone, or makes a new one. The answer never shows whether the email was already known.
  Coordinators approve, waitlist, or decline applications, many at once; approval starts screening
  and queues a welcome email with a magic link.

  # ---------------------------------------------------------------------------
  # INT-001: Forms part (PW_IntakeFormsService)
  # ---------------------------------------------------------------------------

  @card:INT-001 @api @op:Intake.getPublicForm @public
  Scenario: Read an active form by its web address, for the public Apply page
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And nobody is signed in to the portal
    When the visitor posts to portwood/v1/intake/getPublicForm with:
      """json
      { "slug": "volunteer-with-us" }
      """
    Then the answer is HTTP 200 with an IntakeFormView whose name is "Volunteer With Us" and active is true
    And the questions come back in Order 1, 2, 3 with their labels, types, and required flags
    And the answer holds only the IntakeFormView fields: no owner, no Contact data, no other record fields

  @card:INT-001 @api @op:Intake.getPublicForm @public @negative
  Scenario: Get public form is refused: This form is not taking applications right now
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And an Intake Form "Old Form" with Public URL Slug "old-form" and Active false
    When the visitor posts to portwood/v1/intake/getPublicForm with slug "old-form"
    Then the answer is HTTP 400 with label key "PW_Error_Int_Form_Closed"

  @card:INT-001 @api @op:Intake.getPublicForm @public @negative
  Scenario: An unknown web address gets the same closed-form answer
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    When the visitor posts to portwood/v1/intake/getPublicForm with slug "no-such-form"
    Then the answer is HTTP 400 with label key "PW_Error_Int_Form_Closed"

  @card:INT-001 @api @op:Intake.getPublicForm @public @bulk
  Scenario: Get public form stays within budget with 200 questions on file
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And Intake Form "Volunteer With Us" has 200 Form Questions
    When the visitor posts to portwood/v1/intake/getPublicForm with slug "volunteer-with-us"
    Then the call uses at most 2 SOQL queries, 0 DML statements, and 300 ms of CPU
    And the answer has 200 questions in Order

  @card:INT-001 @api @op:Intake.listForms
  Scenario: List forms for the Form Builder
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And an Intake Form "Event Helpers" with Public URL Slug "event-helpers" and Active false
    When "Andy Admin" calls Intake.listForms
    Then the call succeeds and returns IntakeFormViews for "Volunteer With Us" and "Event Helpers"
    And "Volunteer With Us" comes back with 3 questions and active true

  @card:INT-001 @api @op:Intake.listForms @negative @security
  Scenario: List forms runs in user mode
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And a staff user "Una Unlisted" with no Portwood permission set
    When "Una Unlisted" calls Intake.listForms
    Then the call returns no forms, or is refused

  @card:INT-001 @api @op:Intake.saveFormDraft
  Scenario: Save a form and its questions from the Form Builder
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    When "Andy Admin" calls Intake.saveFormDraft with:
      """json
      {
        "draft": {
          "name": "Tutor Application",
          "slug": "tutor-application",
          "programId": "{Program Food Bank}",
          "autoApprove": false,
          "questions": [
            { "label": "Subjects you can teach", "questionType": "Multi-Select", "required": true, "sortOrder": 1, "options": ["Math", "Reading", "Science"] },
            { "label": "Your phone", "questionType": "Phone", "required": false, "sortOrder": 2, "options": [], "mapsToField": "MobilePhone" }
          ]
        }
      }
      """
    Then the call succeeds and returns an IntakeFormView with a formId, slug "tutor-application", and active false
    And one Intake Form "Tutor Application" is saved with Public URL Slug "tutor-application" and Active false
    And it has 2 Form Questions, the second with Maps To Contact Field "MobilePhone"

  @card:INT-001 @api @op:Intake.saveFormDraft @negative
  Scenario: Save form draft is refused: Another form already uses that web address. Pick a different one
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    When "Andy Admin" calls Intake.saveFormDraft with a new form named "Copy Form" and slug "volunteer-with-us"
    Then the call is refused with "PW_Error_Int_Slug_Taken"
    And no Intake Form "Copy Form" is saved

  @card:INT-001 @api @op:Intake.saveFormDraft @negative
  Scenario: Save form draft is refused when a question maps to a field Portwood cannot fill
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    When "Andy Admin" calls Intake.saveFormDraft with a new form whose question maps to field "OwnerId"
    Then the call is refused with "PW_Error_Int_Bad_Field_Map"
    And no Intake Form is saved

  @card:INT-001 @api @op:Intake.saveFormDraft @negative
  Scenario: Save form draft is refused when the draft is not complete
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And these cases, each tried on its own:
      | problem                                      |
      | the name is blank                            |
      | the slug is "Has Spaces And CAPS!"           |
      | a Picklist question has no options           |
    When "Andy Admin" calls Intake.saveFormDraft with a new form where the case's problem
    Then the call is refused with "PW_Error_Validation"

  @card:INT-001 @api @op:Intake.getPublicForm @op:Intake.publishForm @public
  Scenario: Make a form live at its public web address
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And an Intake Form "Event Helpers" with Public URL Slug "event-helpers", Active false, and 2 Form Questions
    When "Andy Admin" calls Intake.publishForm with the Id of Intake Form "Event Helpers"
    Then the call succeeds and returns an IntakeFormView with active true
    And Intake Form "Event Helpers" has Active true
    And the visitor can read it through portwood/v1/intake/getPublicForm with slug "event-helpers"

  @card:INT-001 @api @op:Intake.publishForm @negative
  Scenario: Publish form is refused for a form that does not exist
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    When "Andy Admin" calls Intake.publishForm with the Id of a deleted Intake Form
    Then the call is refused with "PW_Error_Not_Found"

  # ---------------------------------------------------------------------------
  # INT-002: Applications part (PW_IntakeApplicationsService)
  # ---------------------------------------------------------------------------

  @card:INT-002 @api @op:Intake.submitApplication @public
  Scenario: Take a public application; match or create the Contact; the answer is the same for known and unknown emails
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And a Contact "Ava Reed" with Email "ava.reed@example.org"
    And nobody is signed in to the portal
    When the visitor posts to portwood/v1/intake/submitApplication twice, once for "ava.reed@example.org" and once for the unknown "new.person@example.org", each with every required answer, an empty honeypot, and startedAt 2 minutes ago
    Then both answers are HTTP 200 with the same SubmitResult: accepted true and the same messageKey
    And both answers take about the same time
    And the Application for "ava.reed@example.org" is linked to the existing Contact "Ava Reed" and no second "Ava Reed" Contact exists
    And a new Contact with Email "new.person@example.org" and Volunteer Status "Applicant" is saved with its own Application
    And each Application (PW_Application__c) has Status "Submitted", Source "Portal", Intake Form "Volunteer With Us", and 1 Application Answer for "Why do you want to help?"
    And an Outgoing Provider Request with Kind "Application Submitted" is saved for each Application, and the visitor publishes no event (A39)

  @card:INT-002 @api @op:Intake.submitApplication @public
  Scenario: A public application matches by name and phone when the email is new
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And a Contact "Ben Ortiz" with Email "ben@old.example.org" and Phone "555-0100"
    When the visitor posts to portwood/v1/intake/submitApplication for "Ben Ortiz" with email "ben@new.example.org", phone "555-0100", and every required answer
    Then the answer is HTTP 200 with accepted true
    And the Application is linked to the existing Contact "Ben Ortiz"

  @card:INT-002 @api @op:Intake.submitApplication @public
  Scenario: A mapped answer fills the Contact field
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    When the visitor posts to portwood/v1/intake/submitApplication for "Cy Lane" with "Your birthday" answered "2001-04-09" and every required answer
    Then the new Contact "Cy Lane" has Birthdate 2001-04-09

  @card:INT-002 @api @op:Intake.submitApplication @public @negative
  Scenario: Submit application is refused: Answer every question marked Required
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    When the visitor posts to portwood/v1/intake/submitApplication for "Dee Moss" with no answer to "Why do you want to help?"
    Then the answer is HTTP 400 with label key "PW_Error_Int_Required_Answer"
    And no Application and no Contact "Dee Moss" is saved

  @card:INT-002 @api @op:Intake.submitApplication @public @negative
  Scenario: Submit application is refused for a closed form
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And Intake Form "Volunteer With Us" has Active false
    When the visitor posts to portwood/v1/intake/submitApplication for "Dee Moss" with form slug "volunteer-with-us"
    Then the answer is HTTP 400 with label key "PW_Error_Int_Form_Closed"
    And no Application is saved

  @card:INT-002 @api @op:Intake.submitApplication @public @negative
  Scenario: Submit application is refused when the fields are not valid
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And these cases, each tried on its own:
      | problem                                                  |
      | email "not-an-email"                                     |
      | a firstName 41 characters long                           |
      | an answer whose questionId belongs to another Intake Form |
      | an unknown field "isAdmin" in the body                   |
    When the visitor posts to portwood/v1/intake/submitApplication with the case's problem
    Then the answer is HTTP 400 with label key "PW_Error_Validation"
    And no Application is saved

  @card:INT-002 @api @op:Intake.submitApplication @public
  Scenario: A filled honeypot or a too-fast form gets the normal answer but saves nothing
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And the Portwood Settings Fastest Human Form is 5 seconds
    When the visitor posts to portwood/v1/intake/submitApplication once with the honeypot filled in and once with startedAt 1 second ago
    Then both answers are HTTP 200 with the same SubmitResult a real applicant gets
    And no Application and no Contact is saved

  @card:INT-002 @api @op:Intake.submitApplication @public @negative @security
  Scenario: Too many applications from one email and address are refused
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And the Portwood Settings Applications per Email per Day is 3
    And the visitor already submitted 3 applications for "ava.reed@example.org" today from the same IP
    When the visitor posts to portwood/v1/intake/submitApplication again for "ava.reed@example.org" from the same IP
    Then the answer is HTTP 429 with label key "PW_Error_Rate_Limited"
    And no new Application is saved
    And a Rate Limit Bucket (PW_Rate_Limit_Bucket__c) holds a digest, not the email or the IP

  @card:INT-002 @api @op:Intake.submitApplication @public @bulk
  Scenario: Submit application stays within budget with 200 Contacts and 100 answers
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And 200 Contacts with similar names and phones
    And Intake Form "Volunteer With Us" has 100 Form Questions
    When the visitor posts to portwood/v1/intake/submitApplication with 100 answers
    Then the call uses at most 12 SOQL queries, 7 DML statements, 2000 ms of CPU, and 6000 KB of heap

  @card:INT-002 @api @op:Intake.submitPaperApplication
  Scenario: Staff type in a paper application; same matching rules, but staff see the duplicates
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And a Contact "Ava Reed" with Email "ava.reed@example.org"
    And a Contact "Ava Reid" with Phone "555-0199"
    When "Casey Coordinator" calls Intake.submitPaperApplication for "Ava Reed", email "ava.reed@example.org", phone "555-0199", and every required answer
    Then the call succeeds and returns an ApplicationDetail whose summary contactName is "Ava Reed"
    And the duplicates list names "Ava Reid" with a matchReason and a score
    And the Application has Source "Console" and Status "Submitted"
    And an Outgoing Provider Request with Kind "Application Submitted" is saved for the Application, and "Casey Coordinator" publishes no event (A39)

  @card:INT-002 @api @op:Intake.submitPaperApplication @negative
  Scenario: A paper application is refused without required answers
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    When "Casey Coordinator" calls Intake.submitPaperApplication for "Dee Moss" with no answer to "Why do you want to help?"
    Then the call is refused with "PW_Error_Int_Required_Answer"

  @card:INT-002 @api @op:Intake.submitPaperApplication @negative @security
  Scenario: Paper applications run in user mode
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And a staff user "Una Unlisted" with no Portwood permission set
    When "Una Unlisted" calls Intake.submitPaperApplication for "Dee Moss" with every required answer
    Then the call is refused
    And no Application is saved

  @card:INT-002 @api @op:Intake.listReviewQueue
  Scenario: List applications waiting for a decision
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And Applications for Intake Form "Volunteer With Us" with these Statuses:
      | Applicant | Status    |
      | Ava Reed  | Submitted |
      | Ben Ortiz | In Review |
      | Cy Lane   | Approved  |
    When "Casey Coordinator" calls Intake.listReviewQueue with statuses "Submitted" and "In Review"
    Then the call succeeds and returns ApplicationSummaries for "Ava Reed" and "Ben Ortiz" only, oldest first

  @card:INT-002 @api @op:Intake.getApplicationDetail
  Scenario: Read one application with its answers and possible duplicate Contacts
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And an Application from "Ava Reed" with Possible Duplicate checked and an answer "I like to help" to "Why do you want to help?"
    And a Contact "Ava Reid" with the same Phone as "Ava Reed"
    When "Casey Coordinator" calls Intake.getApplicationDetail with that Application's Id
    Then the call succeeds and returns the answers in Form Question order, the first "I like to help"
    And the duplicates list names "Ava Reid"

  @card:INT-002 @api @op:Intake.getApplicationDetail @negative
  Scenario: Get application detail is refused for an Id that is not an application
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    When "Casey Coordinator" calls Intake.getApplicationDetail with the Id of a deleted Application
    Then the call is refused with "PW_Error_Not_Found"

  @card:INT-002 @api @op:Intake.decideApplications @security
  Scenario: Approve, waitlist, or decline applications; approval queues the welcome email with a magic link
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And 3 Applications with Status "Submitted" for Intake Form "Volunteer With Us"
    And a Screening Plan "Food Bank Basics" for Program "Food Bank"
    When "Casey Coordinator" calls Intake.decideApplications with:
      """json
      { "decision": { "applicationIds": ["{all 3}"], "outcome": "Approved", "note": "Welcome aboard." } }
      """
    Then the call returns 3 RecordResults, each with success true
    And each Application has Status "Approved", Reviewer "Casey Coordinator", and Reviewed On today
    And each applicant has Screening Progress records for the steps of "Food Bank Basics"
    And each applicant has Volunteer Status "Active"
    And a welcome Message with template "PW_Application_Approved" is logged for each applicant, with a magic link to the portal from PortalIdentity.issueWelcomeLinks
    And the magic link carries its key after "#" and the key is stored only as a digest
    And Intake wrote no Login Challenge or Portal Session record itself

  @card:INT-002 @api @op:Intake.decideApplications
  Scenario: Waitlisting and declining save the outcome and the note
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And an Application "A1" and an Application "A2" with Status "Submitted"
    When "Casey Coordinator" calls Intake.decideApplications for "A1" with outcome "Waitlisted" and for "A2" with outcome "Declined" and note "No openings this season"
    Then Application "A1" has Status "Waitlisted"
    And Application "A2" has Status "Declined" and Decision Note "No openings this season"
    And no welcome Message is logged for either applicant

  @card:INT-002 @api @op:Intake.decideApplications @negative
  Scenario: Decide applications is refused when a decline has no reason
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And an Application from "Ava Reed" with Status "Submitted"
    When "Casey Coordinator" calls Intake.decideApplications to decline the Application from "Ava Reed" with no note
    Then the call is refused with "PW_Error_Int_Needs_Reason"
    And the Application from "Ava Reed" still has Status "Submitted"

  @card:INT-002 @api @op:Intake.decideApplications @negative
  Scenario: Decide applications is refused: Someone already decided this application
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And an Application "A1" with Status "Approved" and an Application "A2" with Status "Submitted"
    When "Casey Coordinator" calls Intake.decideApplications for "A1" and "A2" with outcome "Declined"
    Then the RecordResult for "A1" has success false and errorKey "PW_Error_Int_Already_Decided"
    And the RecordResult for "A2" has success true
    And Application "A1" still has Status "Approved"

  @card:INT-002 @api @op:Intake.decideApplications @negative
  Scenario: Deciding more than 200 applications at once is refused
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And 201 Applications with Status "Submitted"
    When "Casey Coordinator" calls Intake.decideApplications for all 201 with outcome "Approved"
    Then the call is refused with "PW_Error_Too_Many"
    And no Application changes

  @card:INT-002 @api @op:Intake.decideApplications @bulk
  Scenario: Approve 200 applications in one call
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And 200 Applications with Status "Submitted"
    When "Casey Coordinator" calls Intake.decideApplications for all 200 with outcome "Approved"
    Then the call uses at most 6 SOQL queries, 3 DML statements, and 3000 ms of CPU
    And 200 welcome Messages are logged

  # ---------------------------------------------------------------------------
  # INT-003: Build a sign-up form (screen "form-builder")
  # ---------------------------------------------------------------------------

  @card:INT-003 @api @ui @op:Intake.listForms @op:Intake.publishForm @op:Intake.saveFormDraft
  Scenario: An admin publishes a form with five questions
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And "Andy Admin" is signed in to the Console
    When "Andy Admin" opens the Console at "#/forms", starts a new form named "Spring Helpers" with web address "spring-helpers", adds five questions, and clicks the blue button through to Publish
    Then the review step listed all five questions before Publish
    And Intake Form "Spring Helpers" is saved with Active true and 5 Form Questions in the order entered

  @card:INT-003 @ui @op:Intake.listForms @op:Intake.publishForm @op:Intake.saveFormDraft
  Scenario: A form question mapped to email is required
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And "Andy Admin" is signed in to the Console
    When "Andy Admin" adds a question in the form builder that maps to Contact field "Email"
    Then the Required switch for that question is on and cannot be turned off
    And the hint says every form needs an email

  @card:INT-003 @api @ui @op:Intake.listForms @op:Intake.publishForm @op:Intake.saveFormDraft
  Scenario: The published form shows on the portal
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And "Andy Admin" published Intake Form "Spring Helpers" with web address "spring-helpers" from the form builder
    When a visitor opens the portal at "#/apply/spring-helpers"
    Then the Apply page shows "Spring Helpers" with its five questions in order

  @card:INT-003 @ui @op:Intake.saveFormDraft
  Scenario: The form builder wizard reaches Publish with required answers and the blue button only
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And "Andy Admin" is signed in to the Console
    When "Andy Admin" starts a new form, fills only the required answers, and clicks only the blue button
    Then the wizard reaches Publish
    And Intake.saveFormDraft was called

  @card:INT-003 @ui @op:Intake.listForms @op:Intake.publishForm @op:Intake.saveFormDraft
  Scenario: Stop saves a form builder draft that can be resumed
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And "Andy Admin" is signed in to the Console
    When "Andy Admin" starts a new form named "Half Done", answers two steps, clicks Stop, and reopens the form builder
    Then the wizard resumes "Half Done" at the step where Stop was clicked
    And Back on each step is a plain link

  @card:INT-003 @ui @op:Intake.publishForm @op:Intake.saveFormDraft @negative
  Scenario: The form builder shows refusals in plain words on the step
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And these cases, each tried on its own:
      | operation     | labelKey                   | message                                                                   |
      | saveFormDraft | PW_Error_Validation        | Something needs a fix. Check the answers marked in red.                   |
      | saveFormDraft | PW_Error_Int_Slug_Taken    | Another form already uses that web address. Pick a different one.         |
      | saveFormDraft | PW_Error_Int_Bad_Field_Map | That question points at a field Portwood can't fill. Pick another field.  |
      | publishForm   | PW_Error_Not_Found         | We couldn't find that. It may have been removed.                          |
    And Intake.the case's operation is set to fail with the case's labelKey
    When "Andy Admin" reaches the step that calls the case's operation
    Then the step shows the case's message

  @card:INT-003 @ui @op:Intake.listForms @bulk @a11y
  Scenario: The forms list stays usable with 200 forms
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And Intake.listForms returns 200 forms
    When "Andy Admin" opens the Console at "#/forms"
    Then the list is paged, sorted, and every row is reachable by keyboard
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------
  # INT-004: Review new applications (screen "review-queue")
  # ---------------------------------------------------------------------------

  @card:INT-004 @api @ui @op:Intake.decideApplications @op:Intake.getApplicationDetail @op:Intake.listReviewQueue @op:Intake.submitPaperApplication
  Scenario: A coordinator approves three applications and screening starts
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And 3 Applications with Status "Submitted" for Intake Form "Volunteer With Us"
    And a Screening Plan "Food Bank Basics" for Program "Food Bank"
    And "Casey Coordinator" is signed in to the Console
    When "Casey Coordinator" opens the Console at "#/applications", checks all 3, clicks Approve, and confirms on the review step
    Then the queue no longer shows the 3 applications
    And each Application has Status "Approved"
    And each applicant has Screening Progress records for "Food Bank Basics"

  @card:INT-004 @api @ui @op:Intake.decideApplications @op:Intake.getApplicationDetail @op:Intake.listReviewQueue @op:Intake.submitPaperApplication @negative
  Scenario: A declined application needs a reason
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And an Application from "Ava Reed" with Status "Submitted"
    And "Casey Coordinator" is signed in to the Console
    When "Casey Coordinator" opens the application from "Ava Reed" at "#/applications", clicks Decline, and leaves the reason blank
    Then the step says "Say why you are declining. We use it to tell them kindly." and the blue button does not finish
    And the Application from "Ava Reed" still has Status "Submitted"

  @card:INT-004 @api @ui @op:Intake.decideApplications @op:Intake.getApplicationDetail @op:Intake.listReviewQueue @op:Intake.submitPaperApplication
  Scenario: A paper application is entered and matched to an existing Contact
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And a Contact "Ava Reed" with Email "ava.reed@example.org"
    And "Casey Coordinator" is signed in to the Console
    When "Casey Coordinator" opens the Console at "#/applications", starts Enter a paper application for "Volunteer With Us", types "Ava Reed" and "ava.reed@example.org" with every required answer, and clicks the blue button
    Then the new Application is linked to the existing Contact "Ava Reed"
    And the screen shows it matched an existing person
    And no second Contact "Ava Reed" is saved

  @card:INT-004 @ui @op:Intake.decideApplications @op:Intake.getApplicationDetail @op:Intake.listReviewQueue @op:Intake.submitPaperApplication @negative
  Scenario: The review queue shows refusals in plain words on the step
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And these cases, each tried on its own:
      | operation              | labelKey                     | message                                                     |
      | listReviewQueue        | PW_Error_Validation          | Something needs a fix. Check the answers marked in red.     |
      | getApplicationDetail   | PW_Error_Not_Found           | We couldn't find that. It may have been removed.            |
      | decideApplications     | PW_Error_Too_Many            | That is too many at once. Pick 200 or fewer and try again.  |
      | decideApplications     | PW_Error_Int_Already_Decided | Someone already decided this application.                   |
      | submitPaperApplication | PW_Error_Int_Required_Answer | Answer every question marked Required.                      |
    And Intake.the case's operation is set to fail with the case's labelKey
    When "Casey Coordinator" runs the step on "#/applications" that calls the case's operation
    Then the step shows the case's message

  @card:INT-004 @ui @op:Intake.listReviewQueue @bulk @a11y
  Scenario: The review queue stays usable with 200 applications
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And Intake.listReviewQueue returns 200 applications
    When "Casey Coordinator" opens the Console at "#/applications"
    Then the list is paged, sorted by Submitted On, and every row is reachable by keyboard
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------
  # INT-005: Apply to volunteer (portal page "apply")
  # ---------------------------------------------------------------------------

  @card:INT-005 @api @ui @op:Intake.getPublicForm @op:Intake.submitApplication @public
  Scenario: A new person applies and gets a thank-you
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And nobody is signed in to the portal
    When the visitor opens the portal at "#/apply/volunteer-with-us", fills in "Eve Park", "eve.park@example.org", and every required answer, and clicks the blue button
    Then the page shows the form's thank-you message
    And one Application from a Contact with Email "eve.park@example.org" is saved with Status "Submitted"
    And no request on the page sent a session field

  @card:INT-005 @ui @op:Intake.getPublicForm @op:Intake.submitApplication @public @negative
  Scenario: A missing required answer is shown on the step
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And nobody is signed in to the portal
    When the visitor opens the portal at "#/apply/volunteer-with-us", leaves "Why do you want to help?" blank, and clicks the blue button
    Then that step shows "Answer every question marked Required." next to the question
    And the visitor's other answers are kept

  @card:INT-005 @api @ui @op:Intake.getPublicForm @op:Intake.submitApplication @public @negative
  Scenario: Too many tries from one place are slowed down
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And the visitor's IP is already at the application rate limit
    When the visitor opens the portal at "#/apply/volunteer-with-us" and submits a complete application
    Then the page shows "Too many tries. Wait a few minutes, then try again."
    And no new Application is saved

  @card:INT-005 @ui @op:Intake.getPublicForm @op:Intake.submitApplication @public @negative
  Scenario: The Apply page shows refusals in plain words on the step
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And these cases, each tried on its own:
      | operation         | labelKey                     | message                                                  |
      | getPublicForm     | PW_Error_Int_Form_Closed     | This form is not taking applications right now.          |
      | submitApplication | PW_Error_Validation          | Something needs a fix. Check the answers marked in red.  |
      | submitApplication | PW_Error_Int_Required_Answer | Answer every question marked Required.                   |
    And Intake.the case's operation is set to fail with the case's labelKey
    When the visitor opens the portal at "#/apply/volunteer-with-us" and submits a complete application
    Then the page shows the case's message

  @card:INT-005 @ui @op:Intake.getPublicForm @op:Intake.submitApplication @public @a11y
  Scenario: The Apply page works on a small screen and by keyboard
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    When the visitor opens "#/apply/volunteer-with-us" at 320 px wide with the browser zoomed to 200% and uses only the keyboard
    Then every control is reachable with visible focus and nothing is cut off
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------
  # INT-006: Decide an application from its record (LWC pwApplicationReview)
  # ---------------------------------------------------------------------------

  @card:INT-006 @api @ui @op:Intake.decideApplications @op:Intake.getApplicationDetail
  Scenario: A coordinator approves from the record page
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And an Application from "Ava Reed" with Status "Submitted"
    And "Casey Coordinator" is signed in to Salesforce
    When "Casey Coordinator" opens the Application from the Applications list view and clicks Approve in the review card
    Then the card shows the Application as Approved
    And the Application has Status "Approved" and a welcome Message is logged for "Ava Reed"

  @card:INT-006 @api @ui @op:Intake.decideApplications @op:Intake.getApplicationDetail @negative
  Scenario: Decline needs a reason
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And an Application from "Ava Reed" with Status "Submitted"
    When "Casey Coordinator" opens the Application, clicks Decline in the review card, and saves with no reason
    Then the card shows "Say why you are declining. We use it to tell them kindly."
    And the Application still has Status "Submitted"

  @card:INT-006 @ui @op:Intake.decideApplications @op:Intake.getApplicationDetail
  Scenario: Answers show in form order
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And an Application from "Ava Reed" with answers to all 3 Form Questions of "Volunteer With Us"
    When "Casey Coordinator" opens the Application
    Then the review card lists "Why do you want to help?", "Your birthday", and "Days you can come" in that order with their answers

  @card:INT-006 @ui @op:Intake.decideApplications @op:Intake.getApplicationDetail @negative
  Scenario: The application card shows refusals in plain words
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And these cases, each tried on its own:
      | operation            | labelKey                     | message                                                     |
      | getApplicationDetail | PW_Error_Not_Found           | We couldn't find that. It may have been removed.            |
      | decideApplications   | PW_Error_Too_Many            | That is too many at once. Pick 200 or fewer and try again.  |
      | decideApplications   | PW_Error_Int_Already_Decided | Someone already decided this application.                   |
    And the Apex call the case's operation is set to fail with the case's labelKey
    When "Casey Coordinator" opens the Application and uses the review card
    Then the card shows the case's message

  @card:INT-006 @ui @op:Intake.decideApplications @op:Intake.getApplicationDetail @bulk @a11y
  Scenario: The application card pages 200 decision results
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    And decideApplications returns 200 RecordResults
    When the review card shows the results
    Then the results are paged and every row is reachable by keyboard

  @card:INT-006 @ui @op:Intake.decideApplications @op:Intake.getApplicationDetail @a11y
  Scenario: The application card links to the Console and passes accessibility checks
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And Intake Form "Volunteer With Us" has these Form Questions:
      | Order | Question (PW_Question_Text__c) | Answer Type (PW_Answer_Type__c) | Required | Maps To Contact Field (PW_Maps_To_Field__c) |
      | 1     | Why do you want to help?       | Long Text                       | true     |                                             |
      | 2     | Your birthday                  | Date                            | false    | Birthdate                                   |
      | 3     | Days you can come              | Multi-Select                    | false    |                                             |
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    When "Casey Coordinator" opens the Application
    Then the "Open in Console" link points at "#/applications" for that Application
    And the card is usable by keyboard only and the sa11y check finds no violations

  @card:INT-002 @api @negative @security
  Scenario: A question can map only to the Contact fields Portwood fills
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And an Intake Form "Volunteer With Us" with:
      | field                              | value                 |
      | Purpose (PW_Purpose__c)            | Volunteer Application |
      | Program (PW_Program__c)            | Food Bank             |
      | Public URL Slug (PW_Url_Slug__c)   | volunteer-with-us     |
      | Active (PW_Active__c)              | true                  |
    And a staff user "Andy Admin" with the "Portwood Admin" permission set group
    When "Andy Admin" saves a Form Question on "Volunteer With Us" straight to the record with Maps To Contact Field "OwnerId"
    Then the save is refused with INVALID_OR_NULL_FOR_RESTRICTED_PICKLIST
    And Intake Form "Volunteer With Us" has no Form Questions
    When "Andy Admin" saves a Form Question on "Volunteer With Us" straight to the record with Maps To Contact Field "MobilePhone"
    Then the Form Question is saved

  @card:INT-004 @ui @op:Intake.getApplicationDetail
  Scenario: Possible duplicates say why in plain words
    Given a coordinator
    And an application from "Sam Lee" with a possible duplicate "Samuel Lee" who has the same phone number
    When the coordinator opens the application in Application Review
    Then the duplicate's reason shows the words of its review-queue label for phone, such as "Same phone number"
    And no reason shows a bare key such as "phone"

  @card:INT-005 @ui @op:Intake.submitApplication
  Scenario: The thank-you shows words, never a label key
    Given a published form "Warehouse helpers" with no Confirmation Message
    And a published form "Event day helpers" whose Confirmation Message is "See you Saturday!"
    When a new person sends "Warehouse helpers"
    Then the page shows the words of the apply.received label, not the key
    And sending "Event day helpers" shows "See you Saturday!"

  @card:INT-008 @api @op:Intake.submitPaperApplication @security
  Scenario: A paper application finds a person the staff member cannot open, without showing them
    Given a chapter coordinator for the "North" chapter
    And a Contact "Jo Park" with email "jo@example.org" that only "South" chapter staff can open
    When the chapter coordinator enters a paper application for "Jo Park" with email "jo@example.org"
    Then the application is linked to the existing Contact, no second Contact is made, and Matched an Existing Person is checked
    And the answer has contactHidden true and a blank contactName
    And no possible duplicate in the answer is a Contact the chapter coordinator cannot open

  @card:INT-008 @api @op:Intake.decideApplications @negative
  Scenario: Approving a Do Not Place person is refused for that application
    Given a coordinator
    And submitted applications from "Kim Diaz", whose Volunteer Status is Do Not Place, and from "Lee Ono"
    When the coordinator approves both
    Then Kim's result is refused with "PW_Error_Int_Do_Not_Place", her application stays Submitted, she stays Do Not Place, and she gets no email
    And Lee's application is Approved and Lee is Active

  @card:INT-008 @api @op:Intake.decideApplications @negative
  Scenario: Moving applications to an existing person takes one application at a time
    Given a coordinator
    And two submitted applications and an existing Contact "Maria Rivera"
    When the coordinator approves both with mergeIntoContactId set to Maria
    Then the call is refused with "PW_Error_Validation"
    And neither application changes

  @card:INT-009 @api @op:Intake.autoApproveApplications @system
  Scenario: An application on an Auto-Approve form is approved without review
    Given a published form "Event day helpers" with Auto-Approve checked, for a program with a screening plan
    When a new person "Ana Ruiz" sends it from the Apply page
    Then the Apply page answers with the same thank-you as any other form
    And soon after, her application is Approved with no reviewer, she is Active, she is on the program's screening plan, and she gets the welcome email with a sign-in link

  @card:INT-009 @api @op:Intake.autoApproveApplications @system @negative
  Scenario: Auto-approve leaves a Do Not Place person for review
    Given a published form "Event day helpers" with Auto-Approve checked
    And a Contact "Kim Diaz" with Volunteer Status Do Not Place
    When Kim sends the form with her email
    Then her application stays Submitted for a coordinator, she stays Do Not Place, and she gets no email

  @card:INT-009 @api @op:Intake.autoApproveApplications @system @bulk
  Scenario: Auto-approve 200 applications from one batch of events
    Given 200 submitted applications on an Auto-Approve form, made by the factory
    When their Application Submitted events arrive in one batch
    Then all 200 are Approved
    And the call stays within 7 SOQL queries, 3 DML statements, and 3000 ms of CPU

  @card:INT-011 @api @op:Intake.autoApproveApplications @system @security
  Scenario: An application from the Apply page is auto-approved through the outbox
    Given Change Data Capture is on for Outgoing Provider Request (PW_Provider_Outbox__c)
    And Sender Address in Portwood Settings is a verified organization-wide address
    And a published form "Event day helpers" with Auto-Approve checked, for a program with a screening plan
    And the site guest has no Create on "Application Submitted" (PW_Application_Submitted__e)
    When a new person "Ana Ruiz" sends it from the Apply page
    Then an Outgoing Provider Request with Kind "Application Submitted" is saved for her application, and the guest publishes nothing
    And within a minute the Automated Process user publishes "Application Submitted" for it
    And her application is Approved with no reviewer, she is Active, and she is on the program's screening plan
    And she gets the welcome email from the Sender Address, with a sign-in link that works once

  @card:INT-011 @api @op:Intake.autoApproveApplications @system @negative
  Scenario: Auto-approve waits for a Sender Address
    Given Sender Address in Portwood Settings is blank
    And a published form "Event day helpers" with Auto-Approve checked
    And a published form "General interest" without Auto-Approve
    When the system calls Intake.autoApproveApplications for one submitted application on each form
    Then the "Event day helpers" application's RecordResult has errorKey "PW_Error_Int_No_Sender", and it stays Submitted
    And the "General interest" application's RecordResult has errorKey "PW_Error_Int_Not_Auto_Approve", and it stays Submitted
    And no email is queued, and PW_ErrorLog has one entry about Sender Address

  @card:INT-011 @api @op:Intake.autoApproveApplications @system @negative
  Scenario: An approval that fails part way is undone and left for a coordinator
    Given 3 submitted applications on an Auto-Approve form, and Sender Address is set
    And enrolling people in the program's screening plan throws
    When their Application Submitted events arrive
    Then all 3 stay Submitted with no reviewer, and their people keep their Volunteer Status
    And no welcome email or sign-in link is made
    And PW_ErrorLog has one entry for the batch

  @card:INT-011 @api @op:Intake.decideApplications @security
  Scenario: The welcome link is never stored or held
    Given quiet hours are on right now
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a submitted application from "Ana Ruiz"
    When "Casey Coordinator" approves it
    Then the welcome email (PW_Application_Approved) is sent at once, not held for quiet hours
    And its logged Message shows "(hidden for security)" in place of the sign-in link

  @card:INT-012 @api @guest @security
  Scenario: A near match under the org's duplicate rules still saves the application
    Given the org has an active Alert duplicate rule on Contact matching name and phone
    And a Contact "Ava Reed" with phone "555-0100" and email "ava.reed@example.org"
    When the site guest applies on the Apply page as "Ava Reed", email "ava.r@example.org", phone "555-0100"
    Then the usual thank-you comes back
    And a new Contact is saved, and the application has Possible Duplicate checked and Matched an Existing Person unchecked

  @card:INT-012 @api @guest @security
  Scenario: A Block duplicate rule links the application to the matched person and leaves it for a coordinator
    Given the org's duplicate rule on Contact blocks a name and phone match
    And a Contact "Ava Reed" with phone "555-0100" and email "ava.reed@example.org"
    And the form "Volunteer With Us" has Auto-Approve checked
    When the site guest applies as "Ava Reed", email "ava.r@example.org", phone "555-0100"
    Then the usual thank-you comes back, with no error and no 500
    And the application is linked to the existing "Ava Reed" with Possible Duplicate checked, and her Contact is unchanged
    And the application stays Submitted, no welcome email is sent, and autoApproveApplications answers "PW_Error_Int_Possible_Duplicate" for it

  @card:INT-012 @api @guest
  Scenario: The email match is found whatever the namesakes
    Given 1,000 Contacts named Reed and an older Contact "Ava Reed" with email "ava.reed@example.org"
    When the site guest applies as "Ava Reed" with email "ava.reed@example.org"
    Then the application is linked to that Contact, no second Contact is made, and Matched an Existing Person is checked

  @card:INT-013 @api @guest @security
  Scenario: The public form refuses a file that is not a document or a picture
    Given the form "Volunteer With Us" has a File question "Your resume"
    When the site guest sends "resume.pdf" whose first bytes are an HTML page
    Then the answer is "PW_Error_Validation", and no file and no application are saved
    And a real PDF named "resume.exe" is taken and saved with the title "Your resume" and the application number

  @card:INT-013 @api @guest @security
  Scenario: A file is taken only for a File question
    Given the form "Volunteer With Us" has a required Long Text question "Why do you want to help?"
    When the site guest answers that question with a file and no text
    Then the answer is "PW_Error_Validation", and nothing is saved

  @card:INT-013 @api @op:Intake.submitApplication @public @security
  Scenario: A question mapped to a field answers may not fill costs known and new emails the same work
    Given the form "Volunteer With Us" has a Text question "Notes" mapped to a Contact field answers may not fill
    And a Contact "Ava Reed" with email "ava.reed@example.org"
    When the site guest applies once as Ava and once as "New Person" with email "new.person@example.org", with the same answers
    Then both answers are the usual thank-you
    And both requests make the same queries, DML statements, and DML rows
    And each request logged one WARNING entry for the "Notes" question, and neither copied its answer to a Contact

  @card:INT-013 @api @op:Intake.submitApplication @public @negative @security
  Scenario: An application that fails before the email match says it did not go through
    Given the form "Volunteer With Us" is active
    And saving the network's rate-limit record fails with UNABLE_TO_LOCK_ROW
    When the site guest applies as "new.person@example.org"
    Then the answer is HTTP 400 with "PW_Error_Int_Not_Saved" and the words "Your application didn't go through. Please try again, or contact us."
    And nothing is saved, and one Portwood Error Log entry with Source "PW_IntakeApplicationsService.submitApplication" and Severity "ERROR" names the step and no person data
    When a Contact "Ava Reed" with email "ava.reed@example.org" exists and the site guest applies as her with the same failure
    Then the answer is the same, and the request makes the same queries, DML statements, and DML rows

  @card:INT-013 @api @op:Intake.submitApplication @public @negative @security
  Scenario: Known and unknown emails get the same answer whatever fails
    Given the form "Volunteer With Us" has a File question "Your resume"
    And a Contact "Ava Reed" with email "ava.reed@example.org"
    And two applications that differ only in their email, "ava.reed@example.org" and "new.person@example.org", with the same name, phone, answers, and file, each sent from its own network
    Then when both save, both answers are the usual thank-you, and both requests make the same queries, DML statements, and DML rows
    And when a limit is reached, an answer is missing, or a file is not a document or a picture, both answers are the same refusal, with the same work up to it
    And when a step before the email match fails, both answers are PW_Error_Int_Not_Saved, with the same work up to it
    And when Ava's Contact is locked by an approval process, or fails a validation rule the org added, both answers are the usual thank-you, Ava's application is saved, and her Contact is unchanged
    And when another transaction holds Ava's Contact so her application cannot be saved, both answers are the usual thank-you
    And when the org's rules refuse every new Contact, so the new person's application cannot be saved, both answers are the usual thank-you
    And when the file, the answers, or the outbox row cannot be saved, both answers are the usual thank-you
    And no request that ran the email match answers PW_Error_Int_Not_Saved

  @card:INT-013 @api @op:Intake.submitApplication @public @security
  Scenario: A file sent through the real portal site is saved with its application
    Given the form "Volunteer With Us" has File questions "Your resume" and "A photo ID"
    When the site guest applies with a real PDF for "Your resume" and a real JPEG for "A photo ID" through the real portal site (the site's address and its API path)
    Then the answer is the usual thank-you
    And one application is saved, and each File answer names the ContentDocument linked to it, titled with its question and the application number
    And no Portwood Error Log entry with Source "PW_IntakeApplicationsService.submitApplication" was written

  @card:INT-014 @api @guest @security
  Scenario: Known and unknown emails cost the public form the same work
    Given Make Households is on
    And a Contact "Ava Reed" with email "ava.reed@example.org"
    When the site guest applies once as Ava and once as "New Person" with email "new.person@example.org"
    Then both submissions make the same number of queries, DML statements, and DML rows
    And Ava's application has an As sent answer with the name and phone typed, and her Contact is unchanged
    And New Person gets a household Account from the follow-up, not in the guest's transaction

  @card:INT-014 @api
  Scenario: A coordinator can open a person who applied on the Apply page
    Given "Casey Coordinator" holds Portwood Coordinator
    When the site guest applies as "New Person" and the follow-up has run
    Then Casey can open New Person's Contact from the review queue, and the queue shows the name

  @card:INT-015 @api @guest @security
  Scenario: Sending someone's email to a closed form does not use up their applications
    Given Applications per Email per Day is 3
    When a stranger sends "ava.reed@example.org" to a closed form 5 times
    Then Ava can still send 3 applications to "Volunteer With Us" today

  @card:INT-015 @api @guest @security
  Scenario: Plus-addressing does not get around the per-email limit
    Given Applications per Email per Day is 3
    When the site guest applies as "ava+1@example.org", "AVA+2@Example.org", and "ava@example.org"
    Then a fourth application as "ava+4@example.org" is refused with "PW_Error_Rate_Limited"

  @card:INT-015 @api @guest
  Scenario: A second application while one is waiting is flagged for a coordinator
    Given "Ava Reed" has a Submitted application on "Volunteer With Us"
    When the site guest applies again as Ava on the same form
    Then the usual thank-you comes back, and the new application is linked to Ava with Possible Duplicate checked

  @card:INT-016 @api @guest @security
  Scenario: A form sent with a made-up start time is treated as automated
    Given Fastest Human Form is 8 seconds
    When a script reads the form with getPublicForm and sends it 1 second later with startedAt set to two minutes ago
    Then the usual thank-you comes back and nothing is saved
    And the same submission with an altered formStamp, or none, saves nothing either

  @card:INT-016 @api @guest
  Scenario: The Apply page sends back the stamp it was given
    Given a visitor opens the Apply page for "Volunteer With Us"
    When they answer every question and press Send after 30 seconds
    Then the application is saved, timed from the stamp getPublicForm gave the page

  @card:INT-017 @api @op:Intake.getLostApplications
  Scenario: Staff count public applications that could not be saved
    Given a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And an active intake form "Volunteer With Us"
    And 2 Portwood Error Log entries with Source "PW_IntakeApplicationsService.submitApplication", Severity "ERROR", and the Id of "Volunteer With Us" as Context ID, the newest an hour ago
    And 1 such entry from 8 days ago, and 1 entry with Severity "WARNING"
    When "Casey Coordinator" calls Intake.getLostApplications
    Then the answer is days 7, count 2, lastAt an hour ago, and formNames ["Volunteer With Us"]
    And the answer holds no log message, stack, or Id

  @card:INT-018 @api @ui @op:Intake.getLostApplications
  Scenario: Coordinators see that public applications could not be saved
    Given a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And an active intake form "Volunteer With Us"
    And 2 Portwood Error Log entries with Source "PW_IntakeApplicationsService.submitApplication", Severity "ERROR", and the Id of "Volunteer With Us" as Context ID, the newest an hour ago
    And 1 such entry from 8 days ago, and 1 entry with Severity "WARNING"
    When "Casey Coordinator" opens Applications in the Console
    Then a warning says 2 applications sent from the Apply page in the last 7 days could not be saved, the last an hour ago, on "Volunteer With Us"
    And it says the people who sent them saw the usual thank-you, and to ask a Portwood admin to look at Portwood Error Logs
    And it shows no log message, stack, or Id

  @card:INT-018 @api @ui @op:Intake.getLostApplications
  Scenario: No banner shows when nothing was lost
    Given a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And no Portwood Error Log entry with Source "PW_IntakeApplicationsService.submitApplication" in the last 7 days
    When "Casey Coordinator" opens Applications in the Console
    Then getLostApplications answers count 0 and no warning shows

  @card:INT-017 @api @op:Intake.getLostApplications @op:Intake.submitApplication @public @negative @security
  Scenario: A lost application is never shown to the person who applied, or to staff without access
    Given an active intake form "Volunteer With Us"
    And a public application on it that could not be saved, logged by submitApplication
    Then the site guest's answer was the usual thank-you, the same as for an application that was saved
    And no portal resource answers getLostApplications
    When a staff user with no Read on Applications calls Intake.getLostApplications
    Then the answer is "PW_Error_Not_Authorized" with no count
