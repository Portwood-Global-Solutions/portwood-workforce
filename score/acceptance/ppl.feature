# Acceptance scenarios for the People service (score/contracts/people.yaml).
# Cards: score/tasks/ppl.yaml. Tags and step conventions: score/acceptance/README.md.

@module:ppl
Feature: People
  Staff pick who in many wizards: log hours for someone, add people to a shift, send a message. They
  all find people the same way, by part of a name or an email, a page at a time, and see only the
  people their access lets them see.

  # ---------------------------------------------------------------------------------------------
  # PPL-001 People service: find people
  # ---------------------------------------------------------------------------------------------

  @card:PPL-001 @api @op:People.listPeople
  Scenario: Find people by part of a name or an email
    Given a coordinator
    And volunteers "Ana Ruiz" (ana@example.org), "Ben Ruiz" (ben@example.org), and "Cara Lee" (cara.ruiz@example.org)
      """
      Contact (FirstName, LastName, Email, PW_Volunteer_Status__c)
      """
    When the coordinator searches people for "ruiz"
    Then the answer has 3 PersonSummaries in this order: "Cara Lee", "Ana Ruiz", "Ben Ruiz"
    And each has only contactId, name, email, volunteerStatus, and chapterName
    And hasMore is false

  @card:PPL-001 @api @op:People.listPeople
  Scenario: People come a page at a time
    Given a coordinator
    And 30 volunteers whose last name is "Smith"
    When the coordinator searches people for "smith" with pageSize 25
    Then the answer has 25 PersonSummaries, pageNumber 1, and hasMore true
    And asking for pageNumber 2 answers the other 5, with hasMore false

  @card:PPL-001 @api @op:People.listPeople @negative
  Scenario: A search shorter than two letters is refused
    Given a coordinator
    When the coordinator searches people for "a"
    Then the call is refused with "PW_Error_Validation"

  @card:PPL-001 @api @op:People.listPeople @security
  Scenario: A Chapter Coordinator finds only their own chapter's people
    Given a Chapter Coordinator for chapter "North"
    And a volunteer "Ana Ruiz" in chapter "North" and a volunteer "Ben Ruiz" in chapter "South"
      """
      Contact.PW_Chapter__c -> PW_Chapter__c by Name
      """
    When the Chapter Coordinator searches people for "ruiz"
    Then the answer has 1 PersonSummary, "Ana Ruiz", with chapterName "North"

  @card:PPL-001 @api @op:People.listPeople @bulk
  Scenario: Searching 200 people stays within budget
    Given a coordinator
    And 200 volunteers whose email ends in "@example.org"
    When the coordinator searches people for "example.org"
    Then the answer has 25 PersonSummaries and hasMore true
    And the call stays within 1 SOQL query, 0 DML statements, 1000 ms of CPU, and 51 rows

  # ---------------------------------------------------------------------------------------------
  # PPL-003 People service: a household Account for every volunteer (A15)
  # ---------------------------------------------------------------------------------------------

  @card:PPL-003 @api @op:People.assignHouseholds @system
  Scenario: A new volunteer gets a household Account of their own
    Given an org without the NPSP household model, with Person Accounts on or off
    And Portwood Settings has Make Households checked and Household Owner "Hana Owner", an active user with a role
    And no session
    When anyone signs up as "Noa Park" with email "noa.park@example.org", and staff add a volunteer "Ava Reed"
      """
      Contact (FirstName, LastName, Email, PW_Volunteer_Status__c, AccountId, PW_Manages_Household__c)
      Account (Name, OwnerId, PW_Is_Household__c)
      """
    Then Noa's Contact has Account "Park Household" with Household checked, owned by "Hana Owner", and Manages Household checked
    And Ava's Contact has its own Account "Reed Household"

  @card:PPL-003 @api @op:People.assignHouseholds @system @negative
  Scenario: People who are not volunteers, or already have an Account, are left alone
    Given Portwood Settings has Make Households checked and a Household Owner
    And a Contact "Dana Lee" with no Volunteer Status and no Account, and a volunteer "Cy Lane" in Account "Acme Logistics"
    When the system runs assignHouseholds for Dana and Cy
    Then the answer is 0, Dana still has no Account, and Cy is still in "Acme Logistics"
    And no Account is created

  @card:PPL-003 @api @op:People.assignHouseholds @system @bulk
  Scenario: The nightly job gives 200 volunteers without an Account a household
    Given Portwood Settings has Make Households checked and a Household Owner
    And 200 volunteers made by the factory with no Account, as if loaded with triggers off
    When PW_HouseholdJob runs
    Then each of the 200 has a household Account of their own, and no two share one
    And each batch stays within 4 SOQL queries, 2 DML statements, and 2000 ms of CPU

  @card:PPL-003 @api @op:People.assignHouseholds @system
  Scenario: In an org with Person Accounts, plain volunteers get a business household Account
    Given an org with Person Accounts and an active business Account record type
    And Portwood Settings has Make Households checked and a Household Owner
    And a volunteer Contact "Noa Park" with no Account, and a volunteer "Pat Gray" who is a person account
      """
      Account (Name, RecordTypeId, IsPersonAccount)
      """
    When the system runs assignHouseholds for Noa and Pat
    Then the answer is 1
    And Noa's Contact has Account "Park Household" with a business record type, set explicitly, and Household checked
    And Pat's person account is unchanged, and no other Account is created

  @card:PPL-003 @api @op:People.assignHouseholds @system @negative
  Scenario: Orgs with NPSP households keep their own model, and Make Households off makes none
    Given an org with the NPSP household model on
    And a volunteer Contact with no Account
    When the system runs assignHouseholds for that Contact
    Then the answer is 0 and no Account is created
    And with Make Households unchecked, an org without NPSP also answers 0

  # ---------------------------------------------------------------------------------------------
  # PPL-004 People service: remove household Accounts left empty (A21)
  # ---------------------------------------------------------------------------------------------

  @card:PPL-004 @api @op:People.removeEmptyHouseholds @system
  Scenario: A household Account left empty by a merge is removed at night
    Given an org without the NPSP household model
    And volunteers "Noa Park" in "Park Household" and "Noa Park" (a duplicate) in "Park Household 2", both with Household checked
    And staff merge the duplicate into the first "Noa Park"
      """
      Account (Name, PW_Is_Household__c)
      """
    When PW_HouseholdCleanupJob runs
    Then "Park Household 2" is in the Recycle Bin and "Park Household" is unchanged
    And the answer is 1

  @card:PPL-004 @api @op:People.removeEmptyHouseholds @system @negative
  Scenario: A household Account that still has a Contact, an Opportunity, or a Case is kept
    Given household Accounts "Lee Household" with a Contact, "Gray Household" with no Contact and an Opportunity, and "Cole Household" with no Contact and a Case
    And an Account "Acme Logistics" with no Contact and Household unchecked
    When the system runs removeEmptyHouseholds for all 4
    Then the answer is 0 and all 4 Accounts are unchanged

  @card:PPL-004 @api @op:People.removeEmptyHouseholds @system @bulk
  Scenario: The nightly job removes 200 empty household Accounts
    Given 200 household Accounts with Household checked and no Contact, Opportunity, Case, or Volunteer Group
    When PW_HouseholdCleanupJob runs
    Then all 200 are in the Recycle Bin
    And each batch stays within 3 SOQL queries, 1 DML statement, and 2000 ms of CPU

  @card:PPL-005 @api @op:People.findStaffUsers
  Scenario: A coordinator finds staff users by name for a picker
    Given active staff users "Dana Lopez" and "Dan Ito", and an inactive staff user "Danielle Fox"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    When "Casey Coordinator" calls People.findStaffUsers with searchText "Dan"
    Then the answer is "Dan Ito" and "Dana Lopez", sorted by name, each with only its Id and name

  @card:PPL-005 @api @op:People.findStaffUsers @security
  Scenario: Portal, guest, and integration users never appear in the staff picker
    Given a portal user "Danny Volunteer", the site guest user, and an integration user "Dan Sync"
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    When "Casey Coordinator" calls People.findStaffUsers with searchText "Dan"
    Then none of them is in the answer
