@module:con
Feature: Console shell
  The Console is the one place staff work in Portwood. Each screen brings its own folder with a
  route file, and the shell finds it, adds it to the menu, and hands it the same generated client.
  Home shows what needs doing today.

  # ---------------------------------------------------------------------------
  # CON-000 Schedule shifts in the demo wizard (Movement 0 example for the regression harness)
  # ---------------------------------------------------------------------------

  @card:CON-000 @ui
  Scenario: A coordinator sets up a shift schedule with the blue button alone
    Given a scratch org with the Portwood Console deployed and an admin with the PW_Admin permission set group
    And the demo "New shift schedule" wizard runs on its mock data
    When the admin opens "{{org}}/app/c__PW_Console#/demo/new-shift-schedule"
    And presses only the blue button on every step, typing "G-1042" for the one required Grant number
    Then every step shows one question, one blue button, and one red Stop button
    And the wizard reaches the review step and then Publish
    And the done step says "Done! It is live." and how many shifts are ready for sign-ups

  @card:CON-000 @ui
  Scenario: The review step reads every answer back before Publish
    Given the admin has answered every step of the demo wizard with its smart defaults and Grant number "G-1042"
    When the review step shows
    Then it reads the answers back as plain sentences: the Saturday shifts from 9:00 AM to 12:00 PM, 6 people each shift at Main Street Pantry, Food Pantry with Pack food boxes, holidays skipped, and Grant number G-1042
    And each sentence has a Change link back to its step
    And the preview shows what volunteers will see
    And nothing is published until the admin presses Publish

  @card:CON-000 @ui @a11y
  Scenario: A coordinator sets up a shift schedule with the keyboard alone
    Given the admin has the demo wizard open
    When the admin uses only Tab, typing, and Enter
    Then focus starts on the question at every step and stays visible
    And Tab reaches the Grant number field and the blue button on every step
    And Enter on the blue button moves through review to Publish

  # ---------------------------------------------------------------------------
  # CON-001 Find your way around the Console
  # ---------------------------------------------------------------------------

  @card:CON-001 @ui
  Scenario: A new screen folder shows up in the menu and at its route
    Given a screen folder "src/screens/sample-screen/" whose route.tsx gives the path "/sample", a menu section "Shifts", and a menu label key
    And no shared route table or menu file names that screen
    When a coordinator opens the Console
    Then the menu lists the screen under "Shifts" with its label from the message catalog
    And opening "{{org}}/lightning/n/PW_Console#/sample" shows the screen
    And clicking the menu entry goes to "#/sample"

  @card:CON-001 @ui
  Scenario: Every screen gets the same client from the provider
    Given two screen folders that each ask the provider for the Console client
    When a coordinator opens the first screen and then the second
    Then both screens receive the same client instance
    And a call made through it is answered by the transport the provider was given: the generated mock transport in Vitest, the Apex REST transport in the org
    And no screen builds its own client, picks its own transport, or writes a raw query

  @card:CON-001 @ui
  Scenario: An unknown route shows the not-found page
    Given a coordinator has the Console open
    When the coordinator opens "{{org}}/lightning/n/PW_Console#/no-such-screen"
    Then the not-found page says the page was not found, in plain words from the message catalog
    And it offers a link back to Home
    And the menu still works

  @card:CON-001 @api @ui
  Scenario: The Console in the org calls Portwood's live services
    Given a scratch org with Portwood deployed and a coordinator with the PW_Coordinator permission set group
    When the coordinator opens "{{org}}/app/c__PW_Console#/"
    Then the provider hands screens the client on the Apex REST transport, not the mock transport
    And each call is a POST to "/services/apexrest/portwood/v1/console/<module>/<operation>" with the session's X-CSRF-Token header
    And a POST to "/services/apexrest/portwood/v1/console/setup/noSuchOperation" answers 404 with label key "PW_Error_Not_Found", a plain message, and no technical detail
    And no screen shows mock or sample answers

  @card:CON-001 @ui
  Scenario: Home shows the tasks and the unfinished drafts
    Given a coordinator with the PW_Coordinator permission set group
    And screen folders that put "Start a new program" and "Create an event" in the menu
    When the coordinator opens Home at "{{org}}/app/c__PW_Console#/"
    Then Home shows a blue button for each task in the menu, with words and an icon
    And Home lists the coordinator's unfinished drafts, or says there are none
    And neither Home nor the menu shows the Movement 0 demo wizard
    And "{{org}}/app/c__PW_Console#/demo/new-shift-schedule" still opens the demo for the CON-000 script

  @card:CON-001 @ui @a11y
  Scenario: The Console shell works by keyboard alone
    Given a coordinator has the Console open
    When the coordinator moves through the menu, opens a screen, and opens Help using only the keyboard
    Then every control is reachable with visible focus
    And axe finds no WCAG 2.1 AA violations
    And every menu item has words and an icon, not an icon alone

  # ---------------------------------------------------------------------------
  # CON-002 Pick up a wizard where you stopped (live wizard adapters)
  # ---------------------------------------------------------------------------

  @card:CON-002 @ui @op:Setup.saveWizardDraft @op:Setup.listWizardDrafts
  Scenario: Stop saves a wizard draft in the org
    Given a coordinator with the PW_Coordinator permission set group
    And the coordinator has answered the first two steps of a Console wizard (the script uses the demo "New shift schedule" wizard, which is always deployed)
    When the coordinator presses the red Stop button on step 3
    Then a Wizard Draft record holds the wizard, the step, and the answers
    And Home lists the draft with its title and "step 3"
    And opening the draft from another browser lands on step 3 with the answers kept

  @card:CON-002 @ui @op:Setup.discardWizardDraft
  Scenario: A draft leaves Home once its wizard is published
    Given a coordinator with a saved draft listed on Home
    When the coordinator opens the draft and presses the blue button through to Publish
    Then the wizard throws the draft away through Setup.discardWizardDraft
    And the Wizard Draft record is gone
    And Home no longer lists the draft

  @card:CON-002 @api @op:Setup.saveWizardDraft @op:Setup.listWizardDrafts
  Scenario: A draft saved through the Console resource comes back on the list
    Given a coordinator with the PW_Coordinator permission set group
    When the coordinator posts a draft with title "Food Sort program", step "roles", and answers to "/services/apexrest/portwood/v1/console/setup/saveWizardDraft"
    Then a POST to "/services/apexrest/portwood/v1/console/setup/listWizardDrafts" returns the draft with the same title, step, and answers
    And the draft's owner is the coordinator

  # ---------------------------------------------------------------------------------------------
  # CON-004 Wizard engine: labeled publish errors and custom step content
  # ---------------------------------------------------------------------------------------------

  @card:CON-004 @ui
  Scenario: A refused Publish reopens the step that fixes it, with its message
    Given a coordinator has the Console open on New Program with the name "Food Rescue" and no role
    And the wizard maps "PW_Error_Shf_No_Roles" to its Roles step
    When the coordinator presses Publish on the review step and the service refuses with "PW_Error_Shf_No_Roles"
    Then the wizard opens the Roles step with the message for "PW_Error_Shf_No_Roles" on it, in plain words
    And focus moves to the message
    And the name "Food Rescue" is still filled in

  @card:CON-004 @ui @negative
  Scenario: A refused Publish with no mapping shows the general message on the review step
    Given a wizard that maps no label keys
    When Publish is refused with "PW_Error_Stale_Record"
    Then the review step shows the message for "PW_Error_Stale_Record" in plain words (apiErrorMessage), not the raw error and not common.wizard.publishFailed
    And every answer is kept
    And when Publish fails with no label key, such as a lost connection, the review step shows common.wizard.publishFailed

  @card:CON-004 @ui
  Scenario: A wizard whose draft cannot be saved says so in its own words
    Given a coordinator has the Console open on New Schedule with "Sorter" picked
    And saving the wizard draft fails
    When the coordinator presses the red Stop button
    Then the step shows the schedule wizard's own draft message, found through draftErrorKey
    And the answers stay on the step, so nothing typed is lost

  @card:CON-004 @ui @negative
  Scenario: A wizard with no draft message of its own falls back to the general one
    Given a wizard whose labels have no draft message
    And saving the wizard draft fails
    When the person presses Stop
    Then the step shows the general message that the draft could not be saved, in plain words

  @card:CON-004 @ui
  Scenario: A step can show a preview instead of a question
    Given a wizard with a step whose content is a preview of the shifts it will make
    When the person reaches that step
    Then the step shows the preview, with Back as a plain link, the blue button, and the red Stop button
    And the blue button goes on to the next step without asking anything

  @card:CON-006 @ui
  Scenario: A step can run work before the wizard moves on
    Given a wizard whose second step has an onNext hook that takes 2 seconds and returns a count
    When the person presses the blue button on that step
    Then the blue button shows it is working and ignores a second press, and Back and Stop wait
    And the next step shows the count the hook returned

  @card:CON-006 @ui @negative
  Scenario: A step whose work fails stays put with its message
    Given a wizard whose second step has an onNext hook that fails with "PW_Error_Mig_Trial_First"
    When the person presses the blue button on that step
    Then the step stays open with the message for "PW_Error_Mig_Trial_First" in plain words
    And every answer is kept

  @card:CON-006 @ui
  Scenario: A wizard can name its main button
    Given a wizard whose publishLabelKey names a label that says "Start"
    When the person reaches the review step
    Then the blue button says "Start"
    And a wizard with no publishLabelKey still says "Publish"

  @card:CON-007 @ui
  Scenario: The Console menu hides parts that are turned off
    Given Portwood Settings with Kiosk On unchecked
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group, signed in to the Console
    When "Casey Coordinator" opens the Console
    Then the menu has no Kiosk entry
    And opening "#/kiosk" still shows that page
