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
