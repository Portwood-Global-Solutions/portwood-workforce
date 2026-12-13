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

  @card:CON-001 @ui @op:Insights.getHomeTodos
  Scenario: Every screen gets the same client from the provider
    Given two screen folders that each ask the provider for the Console client
    And the Console runs on the generated mock transport
    When a coordinator opens the first screen and then the second
    Then both screens receive the same client instance
    And a call made through it, such as Insights.getHomeTodos, is answered by the mock transport
    And no screen builds its own client or writes a raw query

  @card:CON-001 @ui
  Scenario: An unknown route shows the not-found page
    Given a coordinator has the Console open
    When the coordinator opens "{{org}}/lightning/n/PW_Console#/no-such-screen"
    Then the not-found page says the page was not found, in plain words from the message catalog
    And it offers a link back to Home
    And the menu still works

  @card:CON-001 @api @ui @op:Insights.getHomeTodos
  Scenario: Home shows what needs doing today
    Given 3 Submitted Applications, 4 Pending Time Entries, and a Shift tomorrow with 2 Open Spots
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator opens Home in the Console
    Then Home lists a to-do for each kind with its count, in priority order
    And each to-do's blue button goes to the route the answer gives
    And the call stays within 9 SOQL queries and 0 DML statements

  @card:CON-001 @api @op:Insights.getHomeTodos @negative @security
  Scenario: Home to-dos show nothing to a user without a Portwood permission set
    Given 3 Submitted Applications and 4 Pending Time Entries
    And a user with no Portwood permission set
    When that user asks for the Home to-dos
    Then the call is refused with "PW_Error_Not_Authorized" before the service runs
    And no to-do count is sent

  @card:CON-001 @ui @op:Insights.getHomeTodos @bulk
  Scenario: A Home list of 200 to-dos stays usable
    Given the mock transport answers getHomeTodos with 200 to-dos
    When a coordinator opens Home
    Then the list is paged and sorted by priority
    And every to-do can be reached by keyboard

  @card:CON-001 @ui @a11y
  Scenario: The Console shell works by keyboard alone
    Given a coordinator has the Console open
    When the coordinator moves through the menu, opens a screen, and opens Help using only the keyboard
    Then every control is reachable with visible focus
    And axe finds no WCAG 2.1 AA violations
    And every menu item has words and an icon, not an icon alone
